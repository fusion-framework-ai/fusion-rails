# frozen_string_literal: true

module FusionAgent
  # Wires the gem's app/ tree into the host, following FusionRails::Railtie exactly:
  # a Railtie rather than an Engine, so Fusion::Agent:: classes autoload in the
  # host's own namespace and any file can be shadowed by one at the same logical
  # path. The host's model folder stays empty of machinery — like Active Storage,
  # the engagement engine is present in the runtime and absent from the tree.
  class Railtie < Rails::Railtie
    GEM_ROOT = File.expand_path("../..", __dir__)
    APP_PATH = File.join(GEM_ROOT, "app")

    # Settings hang off Rails' own config object, so an application never has to
    # name a constant of ours at boot — initializers run before Zeitwerk can
    # resolve Fusion::Agent.
    config.fusion_agent = ActiveSupport::OrderedOptions.new

    initializer "fusion_agent.deprecator" do |app|
      app.deprecators[:fusion_agent] = FusionAgent.deprecator
    end

    initializer "fusion_agent.defaults" do |app|
      # The model engagements fall back to when neither the engagement nor the agent
      # chooses one — also what the library's own agents (researcher, judge, editor)
      # pin themselves to.
      app.config.fusion_agent.default_model ||= ENV["DEFAULT_AGENT_MODEL"]
    end

    # Before RubyLLM's initializer, which sets a store only when none is set.
    initializer "fusion_agent.model_registry", before: "ruby_llm.active_record" do
      RubyLLM.config.model_registry_store = FusionAgent::ModelCatalogue
    end

    initializer "fusion_agent.autoload_paths", before: :set_autoload_paths do |app|
      %w[controllers models helpers jobs].each do |subdir|
        app.config.autoload_paths << File.join(APP_PATH, subdir)
      end
    end

    # An app's tools live beside its agents, in app/agents/tools, and load without a
    # Tools:: prefix, as Rails loads app/models/concerns without a Concerns:: one.
    initializer "fusion_agent.agent_tools", before: :set_autoload_paths do |app|
      app.paths.add "app/agents/tools", eager_load: true
    end

    # Appended, not prepended: an application that puts its own file at the same
    # logical path — its own engagement show page, its own bubble partial — wins.
    initializer "fusion_agent.view_paths" do
      ActiveSupport.on_load(:action_controller_base) do
        append_view_path File.join(APP_PATH, "views")
      end
    end

    initializer "fusion_agent.helpers" do
      ActiveSupport.on_load(:action_controller_base) do
        helper Fusion::Agent::EngagementsHelper
        helper Fusion::Agent::MessagesHelper
      end
    end

    initializer "fusion_agent.assets" do |app|
      app.config.assets.paths << File.join(APP_PATH, "javascript")
    end

    # Merged before importmap-rails builds the map, so the gem's Stimulus
    # controllers are pinned under the same "controllers" namespace the host's
    # eagerLoadControllersFrom already walks. Nothing is needed in the host.
    initializer "fusion_agent.importmap", before: "importmap" do |app|
      app.config.importmap.paths << File.join(GEM_ROOT, "config", "importmap.rb")
    end

    # After the application's initializers, so nothing there leaves Doorkeeper with settings
    # weaker than these. Last here, because a railtie's initializers run in the order written.
    initializer "fusion_agent.authorization_server", after: :load_config_initializers do
      FusionAgent::AuthorizationServer.configure
    end

    rake_tasks do
      load File.join(GEM_ROOT, "lib", "tasks", "fusion_agent.rake")
    end
  end
end
