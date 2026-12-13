module Fusion::Agent
  # An error of the library's own, such as footage too long to analyze. A tool
  # reports it to the model as { error: } rather than raising (Tool#guarding), so a
  # capability's errors subclass it.
  class Error < StandardError; end

  def self.table_name_prefix
    "fusion_agent_"
  end

  # The app-wide answers to what the library asks of every engager, set once in
  # config/initializers/fusion_agent.rb rather than repeated on every engager. An
  # engager with its own answer overrides the matching method; everything else
  # falls through to these.
  mattr_accessor :default_cost_center, default: ->(engager) { engager }
  mattr_accessor :default_tool_url_options, default: ->(engager) { {} }

  # How many tokens a turn may write. Declared by the app rather than left to the
  # provider, because the provider's answer is either a stale fallback or the model's
  # architectural maximum, and neither is a budget: ruby_llm sends `max_tokens:
  # model.max_tokens || 4096`, so an unrefreshed registry silently caps every agent at
  # 4096 and a refreshed one hands them 128,000. Stating it here makes every environment
  # behave the same with no registry to keep in step — and an agent whose deliverable is
  # genuinely longer raises its own (Fusion::Agent::Base.max_tokens_per_turn).
  #
  # The number has to be generous, because thinking is spent from it. A reasoning model
  # given 4096 thought for 3826 of them and had 270 left to write with, which turned a
  # finished document into 823 characters ending mid-sentence — and the harder the job,
  # the more it thinks, so it starves exactly when the work is largest. Ceilings are not
  # billed, only tokens actually written, so headroom costs nothing until it is used.
  mattr_accessor :default_output_token_limit, default: 8_000

  # The reach of a tool grant whose declaration passes no scope: of its own — the
  # app states its convention once (visibility policy, typically). No usable
  # library default: an app that hasn't configured this must scope every grant.
  mattr_accessor :default_tool_scope, default: ->(engager, model) {
    raise ArgumentError, "no scope for #{model.name} agent tools — pass scope: on " \
      "the grant, or set Fusion::Agent.default_tool_scope (config/initializers/fusion_agent.rb)"
  }

  # How machinery phrases a record when it must name one in message text — a change
  # proposal's description, a conclusion. The default is the record's display name as
  # plain text; an app with a richer grammar substitutes it (fusion_agent:install
  # wires Fusion::Mention::Token.reference, so records read as clickable chips).
  mattr_accessor :record_reference, default: ->(record) {
    record.public_send(Auto::ModelIntrospection.display_method(record.class))
  }

  # How the chat views render agent-authored text. Called with the view context, the
  # text, and the record it rides in (a message or change proposal — its engager is
  # reachable from there). The default is plain markdown; the mention capability
  # substitutes a renderer that also resolves record tokens into chips.
  mattr_accessor :markdown_renderer, default: ->(view, text, record) {
    view.markdown_to_html(text)
  }

  # markdown_renderer's sibling for machinery phrases — a proposal's "the change to
  # Ringo Starr" line — which are plain text, never markdown. The default returns
  # the words as they stand and lets ERB escape them at output; only a renderer
  # returning markup (an app resolving record tokens into chips) marks its result
  # html_safe itself.
  mattr_accessor :phrase_renderer, default: ->(view, text, record) { text }

  # An engager's cost center: its own answer, else the app's default.
  def self.cost_center_for(engager)
    engager && (engager.try(:cost_center) || default_cost_center.call(engager))
  end

  # The models this app offers, by RubyLLM model id; nil means the default only.
  mattr_accessor :models, default: nil

  def self.default_model
    Rails.application.config.fusion_agent.default_model.presence || RubyLLM.config.default_model
  end

  def self.offered_models = Array(models).presence || [ default_model ]

  # The transcription model a person dictates a reply through, such as
  # "scribe_v2_realtime". Nil offers no dictation: each one is paid for.
  mattr_accessor :dictation_model, default: nil

  # A realtime model writes the words as they are spoken, over a socket the browser
  # opens to the provider. Any other model transcribes the recording once it ends.
  def self.live_dictation? = dictation_model.to_s.end_with?("_realtime")

  # Whether an MCP client, such as Claude, may use a user's record tools with one of
  # that user's access tokens. Off by default: it is a way in that no page offers.
  mattr_accessor :offer_tools_over_mcp, default: false

  # RubyLLM writes its whole catalogue into the registry table the first time it
  # finds the table empty. Seeding the offered models first prevents that.
  def self.seed_model_registry
    offered_models.each do |model_id|
      info = RubyLLM.models.find(model_id)
      next if RubyLLM::ActiveRecord::Model.exists?(model_id: info.id, provider: info.provider)

      # A savepoint: a unique violation would otherwise abort the engagement's
      # transaction. Two processes seeding at once raise RecordInvalid (RubyLLM's
      # uniqueness validation) or RecordNotUnique; either way the row exists.
      RubyLLM::ActiveRecord::Model.transaction(requires_new: true) do
        RubyLLM::ActiveRecord::Model.from_llm(info).tap { |row| row.name ||= info.id }.save!
      end
    rescue ActiveRecord::RecordNotUnique
      next
    rescue ActiveRecord::RecordInvalid => error
      next if error.record.errors.of_kind?(:model_id, :taken)

      Rails.logger.warn("fusion-agent: could not seed #{model_id.inspect} into RubyLLM's registry: " \
        "#{error.record.errors.full_messages.to_sentence}")
    rescue RubyLLM::ModelNotFoundError => error
      Rails.logger.warn("fusion-agent: Fusion::Agent.models names #{model_id.inspect}, " \
        "which RubyLLM's catalogue does not have (#{error.message}); not seeded")
    end
  end

  # Checked on every create rather than once per process: a host's transactional
  # tests empty the table after each test. If nothing offered is in the catalogue
  # the engagement is refused, because RubyLLM would otherwise write every model in.
  def self.ensure_model_registry
    return unless RubyLLM::ActiveRecord::Model.none?

    seed_model_registry
    return unless RubyLLM::ActiveRecord::Model.none?

    RubyLLM::ActiveRecord::Model.from_llm(RubyLLM.models.find(default_model)).save!
  rescue RubyLLM::ModelNotFoundError, ActiveRecord::RecordInvalid => error
    raise ArgumentError, "no offered model is in RubyLLM's catalogue (Fusion::Agent.models = " \
      "#{offered_models.inspect}, default #{default_model.inspect}): #{error.message}"
  end

  # Called from the host's routes file, which loads late enough to name this
  # constant. The path stays /agent; only the
  # helpers carry the fusion_ prefix (fusion_agent_engagement_path).
  def self.draw_routes(router)
    router.instance_exec do
      namespace :fusion, path: nil do
        namespace :agent do
          # The generic conversation page: any engagement, gated on viewing its engager.
          resources :engagements, only: :show do
            resources :messages, controller: "engagement/messages", only: :create
            resources :dictations, controller: "engagement/dictations", only: :create
            resource :live_dictation, controller: "engagement/live_dictations", only: %i[ create update ]
            # Named for what it retries rather than what it produces
            resource :failure_retry, controller: "engagement/failure_retries", only: :create
          end
          # JSON whatever the client's Accept header says, so a refusal is JSON too.
          resource :mcp, controller: "mcp", only: %i[ create show ], format: false, defaults: { format: :json }
        end
      end

      # Where an MCP client signs a user in. Drawn at the root, where a client looks for
      # the documents that describe it, and there only while the tools are offered.
      constraints ->(_request) { Fusion::Agent.offer_tools_over_mcp } do
        use_doorkeeper do
          controllers authorizations: "fusion/agent/oauth/authorizations",
            authorized_applications: "fusion/agent/oauth/authorized_applications"
          skip_controllers :applications, :token_info
        end
        get ".well-known/oauth-protected-resource/agent/mcp", to: "fusion/agent/oauth/resource_metadata#show",
          as: :fusion_agent_oauth_resource_metadata, format: false, defaults: { format: :json }
      end
    end
  end
end
