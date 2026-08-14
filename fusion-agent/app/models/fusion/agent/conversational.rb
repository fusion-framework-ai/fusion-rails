# A record whose agent engagements are surfaced as a conversation on screen. Including
# this is the whole recipe (it pulls in Fusion::Agent::Engagable) — a conversational record
# needs only:
#
#   include Fusion::Agent::Conversational                     # engage, access, broadcast, rendering
#   after_create_commit :start_conversation!          # start the conversation
#   def after_agent_turn(engagement) ... end          # land each turn's results
#   app/views/<collection>/_conversation.html.erb     # its pane, wrapping "fusion/agent/engagements/messages"
#
# The concern re-broadcasts the pane whenever the record is touched (a new message
# touches its engagement, which touches the record) and resolves the pane's partial by
# convention, so the generic messages controller can echo any engager's conversation
# without knowing its type.
module Fusion::Agent::Conversational
  extend ActiveSupport::Concern
  include Fusion::Agent::Engagable

  # The registry behind description-less uses_auto_tool grants: each
  # provides_agent_tool_crud_access_to declaration deposits a spec builder here, and
  # the agent side resolves it at first use (lazily, so models and routes are
  # loaded by then).
  def self.provided_tool_specs = @provided_tool_specs ||= {}

  # The attributes a generated form-proposal tool accepts: the resource's own permit
  # list, read from its auto-controller — the same filter that bounds the form
  # submission bounds what a proposer can pre-fill.
  def self.form_attributes_for(plural)
    model = plural.classify.constantize
    controller = AutoController.controller_for_model(model)
    if controller
      controller.permitted_attributes
    else
      model.column_names.map(&:to_sym) - %i[id created_at updated_at]
    end
  end

  # Those attributes as params the model can fill in without guessing: an enum names
  # the values it accepts, a column's type stops every field claiming to be text, and
  # a foreign key says it wants an id and where ids come from. All read off the model,
  # so a resource that gains a column or a status describes itself with no edit here.
  def self.form_param_specs_for(plural, proposed: false, findable: [])
    model = plural.classify.constantize
    subject = proposed ? "The proposed new" : "The #{plural.singularize.humanize.downcase}'s"

    form_attributes_for(plural).index_with do |attribute|
      spec = { required: false, desc: form_param_description(model, attribute, subject, findable) }
      if (values = model.defined_enums[attribute.to_s])
        spec[:enum] = values.keys
      elsif (type = form_param_type(model, attribute))
        spec[:type] = type
      end
      spec
    end
  end

  # A foreign key is the one attribute the model cannot reason its way to, so it says
  # it holds an id — and names the tool that hands them out, but only where the engager
  # granted that find: pointing at a tool the agent hasn't got invites a made-up call.
  def self.form_param_description(model, attribute, subject, findable)
    described = "#{subject} #{attribute.to_s.humanize.downcase}"
    association = belongs_to_behind(model, attribute)
    return described unless association

    plural = association.name.to_s.pluralize
    "#{described} — an id#{", from find_#{plural}" if findable.include?(plural)}"
  end

  # Only when the column isn't text: string is the default, and an enum's values are
  # strings whatever the column stores them as.
  def self.form_param_type(model, attribute)
    case model.columns_hash[attribute.to_s]&.type
    when :boolean then :boolean
    when :integer then :integer
    when :decimal, :float then :number
    end
  end

  # The association a foreign key stands for, or nil when the column is just a column.
  def self.belongs_to_behind(model, attribute)
    model.reflect_on_all_associations(:belongs_to).find do |reflection|
      !reflection.polymorphic? && reflection.foreign_key.to_s == attribute.to_s
    end
  end

  included do
    delegate :turns_taken, to: :conversation, allow_nil: true
    delegate :concluded?, to: :conversation, prefix: true, allow_nil: true
    delegate :conversation_agent_class, to: :class
  end

  class_methods do
    # The agent this record's conversations engage — the declaration
    # start_conversation! reads. Class-level, so a subtype's declaration travels
    # with its class (each subtype declares its own partner).
    def converses_with(agent_class) = @conversation_agent_class = agent_class
    def conversation_agent_class = @conversation_agent_class

    # The access half of the tool contract. The agent's uses_auto_tool declarations
    # are the tools — and stay the whitelist; this provides what they reach: CRUD
    # access to resources, generated entirely from ActiveRecord and each resource's
    # auto-controller declarations, no model-specific code. Scoping is evaluated on
    # the engager (tools run in jobs, where Current is unset), so policy rides a
    # lambda — the app-wide convention (Fusion::Agent.default_tool_scope) unless the
    # declaration passes its own:
    #
    #   provides_agent_tool_crud_access_to :people, :organizations, :projects
    #   provides_agent_tool_crud_access_to :people, scope: -> { Person.for_user(user) }
    #
    # An explicit scope: is model-specific, so it goes with a single resource.
    #
    # only: defaults to the GET half of the resource, which is the doctrine itself —
    # :index finds; :new and :edit request the resource's own forms, pre-filled
    # through its permit filter and broadcast as proposals only the human can submit.
    # The write half (:create/:update/:destroy — the agent executing directly) is
    # deliberately unbuilt until a ratification-artifact case needs it.
    def provides_agent_tool_crud_access_to(*resource_names, scope: nil, only: [ :index, :show, :new, :edit ])
      unless (unbuilt = only - [ :index, :show, :new, :edit ]).empty?
        raise ArgumentError,
          "provides_agent_tool_crud_access_to cannot grant #{unbuilt.inspect} — " \
          "only the GET half (:index, :show, :new, :edit) is built"
      end
      if scope && resource_names.many?
        raise ArgumentError,
          "an explicit scope: is model-specific — grant it one resource, or grant " \
          "several and let Fusion::Agent.default_tool_scope supply each model's scope"
      end

      resource_names.each do |resource_name|
        plural = resource_name.to_s
        resource_scope = scope || default_tool_scope_for(plural)
        agent_tool_find_scopes[plural] = resource_scope if only.include?(:index)
        provide_agent_find_tool(plural, resource_scope) if only.include?(:index)
        provide_agent_show_tool(plural, resource_scope) if only.include?(:show)
        provide_agent_new_proposal_tool(plural, resource_scope) if only.include?(:new)
        provide_agent_edit_proposal_tool(plural, resource_scope) if only.include?(:edit)
      end
      provide_agent_find_anything_tool
    end

    # The find scopes this engager has granted, plural => lambda — what
    # find_anything walks, so its reach is the sum of the typed finds' reach by
    # construction, never more.
    def agent_tool_find_scopes = @agent_tool_find_scopes ||= {}

    private
      # The declaration-less scope: the app's convention, resolved lazily so models
      # load at first tool use, and run on the engager exactly as an explicit
      # scope: lambda would be.
      def default_tool_scope_for(plural)
        -> { Fusion::Agent.default_tool_scope.call(self, plural.classify.constantize) }
      end

      def provide_agent_find_tool(plural, scope)
        define_method "find_#{plural}" do |query:|
          records = instance_exec(&scope)
          AutoController.search_in_scope(records.klass, records, query)
            .limit(10).map { |record| agent_tool_record_json(record) }
        end
        Fusion::Agent::Conversational.provided_tool_specs["find_#{plural}"] = -> {
          { description: "Find #{plural.humanize.downcase} by any part of their details.",
            params: { query: "Text to match, e.g. all or part of a name" } } }
      end

      # The union find, for when the model doesn't know what type a name refers to.
      # Deliberately NOT the UI's Auto::Search: that resolves scopes from controller
      # lambdas written against Current, which is unset in the jobs tools run in —
      # here each granted find scope is walked instead, so the union can only reach
      # what the typed tools already reach.
      def provide_agent_find_anything_tool
        define_method :find_anything do |query:|
          self.class.agent_tool_find_scopes.flat_map do |plural, grant_scope|
            records = instance_exec(&grant_scope)
            AutoController.search_in_scope(records.klass, records, query)
              .limit(5).map { |record| agent_tool_record_json(record) }
          end
        end
        Fusion::Agent::Conversational.provided_tool_specs["find_anything"] = -> {
          { description: "Search every resource at once — use when you don't know " \
              "what type of thing the name refers to; when you do, prefer the " \
              "resource's own find tool. Results carry each record's type.",
            params: { query: "Text to match, e.g. all or part of a name" } } }
      end

      def provide_agent_show_tool(plural, scope)
        singular = plural.singularize
        define_method "show_#{singular}" do |id:|
          record = instance_exec(&scope).find(id)
          agent_tool_record_json(record).merge(agent_tool_record_children(record))
        end
        Fusion::Agent::Conversational.provided_tool_specs["show_#{singular}"] = -> {
          { description: "Show a #{singular.humanize.downcase}'s full details and its " \
              "related records — use it to answer questions about its relationships, " \
              "hopping through the references in the result for anything deeper.",
            params: { id: "The #{singular.humanize.downcase}'s id, from find_#{plural}" } } }
      end

      def provide_agent_new_proposal_tool(plural, scope)
        singular = plural.singularize
        define_method "new_#{singular}" do |**attributes|
          model = instance_exec(&scope).klass
          propose_agent_form(
            Rails.application.routes.url_helpers.public_send(
              "new_#{singular}_path", **agent_tool_url_options, inline: 1,
              model.model_name.param_key => attributes.compact),
            description: "the new #{singular.humanize.downcase}",
            proposing: :creation, subject_type: model.name)
          { proposed: "the new #{singular.humanize.downcase} form, pre-filled " \
            "for the user to review and submit" }
        end
        Fusion::Agent::Conversational.provided_tool_specs["new_#{singular}"] = -> {
          { description: "Put a pre-filled new-#{singular.humanize.downcase} form in " \
              "front of the user to review and create. It appears beneath the " \
              "conversation; the user may adjust it before submitting. You cannot submit it.",
            params: Fusion::Agent::Conversational.form_param_specs_for(
              plural, findable: agent_tool_find_scopes.keys) } }
      end

      def provide_agent_edit_proposal_tool(plural, scope)
        singular = plural.singularize
        define_method "edit_#{singular}" do |id:, **attributes|
          record = instance_exec(&scope).find(id)
          propose_agent_form(
            Rails.application.routes.url_helpers.public_send(
              "edit_#{singular}_path", record, **agent_tool_url_options, inline: 1,
              record.model_name.param_key => attributes.compact),
            description: "the change to", proposing: :change, subject: record)
          { proposed: "the edit form for #{agent_tool_record_display(record)}, " \
            "pre-filled with the change for the user to review and submit" }
        end
        Fusion::Agent::Conversational.provided_tool_specs["edit_#{singular}"] = -> {
          { description: "Put a #{singular.humanize.downcase}'s edit form in front of " \
              "the user, pre-filled with a proposed change over their current details. " \
              "Pass only the fields being changed. The user may adjust it before " \
              "submitting; you cannot submit it.",
            params: { id: "The #{singular.humanize.downcase}'s id, from find_#{plural}" }
              .merge(Fusion::Agent::Conversational.form_param_specs_for(
                plural, proposed: true, findable: agent_tool_find_scopes.keys)) } }
      end
  end

  # The record's conversation threads: its engagements with its declared agent, and
  # nothing else. Other agents may also engage the record (writers, researchers) —
  # those are machinery, not conversations, however many there are; an engager that
  # declares no partner has no conversations at all.
  def conversations
    return agent_engagements.none unless conversation_agent_class
    agent_engagements.where(agent_type: conversation_agent_class.name)
  end

  # The current thread: the one taking a turn right now (with_conversation), else
  # the newest — single-thread engagers never notice the difference.
  def conversation
    @active_conversation || conversations.last
  end

  # Whether the engagement is one of this record's conversation threads, decided
  # from data (agent_type) — broadcasts run on freshly loaded instances, so no
  # per-instance state can be trusted here.
  def conversation_thread?(engagement)
    conversation_agent_class.present? &&
      engagement.agent_type == conversation_agent_class.name
  end

  # The thread currently taking a turn is "the conversation" for the turn's
  # duration, so tools land proposals on the thread that asked and the empty-reply
  # guard protects every human-facing thread, not just the newest.
  def with_conversation(engagement)
    @active_conversation = engagement if conversation_thread?(engagement)
    yield
  ensure
    @active_conversation = nil
  end

  # Find-or-start the record's conversation with its declared agent — idempotent,
  # so a double submit can't fork the chat. Callers with richer openings (a message,
  # an opening tool call) use engage_agent! directly.
  def start_conversation!
    return conversation if conversation.present? && !conversation.concluded?
    engage_agent!(conversation_agent_class)
  end

  # The agent's own declaration that the conversation is finished — reached as a tool,
  # so an agent can end the conversation instead of only saying closing-sounding words
  # and carrying on. Until this existed, every conclusion came from outside the
  # conversation: the turn budget's brake, or the engager's own domain events.
  #
  # No arguments. The agent's closing message speaks to the human; the conclusion notice
  # carries its own standing wording.
  def conclude_conversation
    conversation&.conclude!
    true
  end

  # The agent's upfront guess at how many exchanges the conversation takes — the
  # denominator of the on-screen "how long" indicator. nil (hiding the indicator)
  # when there's no conversation or the agent doesn't estimate.
  def expected_turns
    conversation&.agent_class&.expected_turns
  end

  def turns_remaining
    return unless expected_turns
    [ expected_turns - turns_taken, 0 ].max
  end

  # Whether this record's machinery is working right now — the progress strip's
  # question, answered from the conversation's ledger-derived activity
  # (Fusion::Agent::Engagement#current_activity), never from timestamps. An engager
  # whose work runs outside its conversation threads overrides (a document whose
  # writer engages it directly reads that engagement instead).
  def agents_working?
    conversation&.current_activity.present?
  end

  # The engager's own conversation pane for a given thread, resolved by base-class
  # convention: a document renders "documents/conversation" with itself as the
  # `document:` local and the thread as `engagement:`. Both the broadcast and the
  # messages-controller echo render through this.
  def conversation_partial(engagement = conversation)
    model_name = self.class.base_class.model_name
    { partial: "#{model_name.collection}/conversation",
      locals: { model_name.element.to_sym => self, engagement: engagement } }
  end

  # Route options every generated proposal path needs beyond the resource itself —
  # the app declares its convention once (config/initializers/fusion_agent.rb); an
  # engager with unusual routing overrides.
  def agent_tool_url_options = Fusion::Agent.default_tool_url_options.call(self)

  private
    # A proposal is a lazy turbo-frame at the resource's own form route, appended to
    # the conversation's live-forms region — which sits outside the morphed pane so an
    # arriving reply never wipes it. The user reviews, adjusts, and submits as
    # themselves; the agent cannot submit at all. Persisted first
    # (Fusion::Agent::Engagement::ChangeProposal), so a refreshed page re-renders any form
    # still awaiting the user. The description carries only phrasing — the proposal names
    # its own subject, so a record's identity is never frozen into prose. A change passes
    # the record it is drafted against; a creation passes only the type it drafts, and its
    # subject arrives when the form is submitted.
    def propose_agent_form(src, description:, proposing:, subject: nil, subject_type: nil)
      proposal = conversation.change_proposals.create!(src: src, description: description,
        proposing: proposing, subject: subject, subject_type: subject_type || subject&.class&.name)
      broadcast_action_to self, action: :append,
        target: ActionView::RecordIdentifier.dom_id(conversation, :change_proposals),
        partial: "fusion/agent/engagements/change_proposal",
        locals: { change_proposal: proposal }
    end

    # What the model sees for a found record: its id and type plus the columns the
    # resource's own index table shows (key_attributes falling back to the permit
    # list) — chat parity with the index page, no per-model serializer. An
    # association column resolves to the record's reference rather than a bare
    # foreign key, so "who does Ringo work for" is already in the result.
    def agent_tool_record_json(record)
      controller = AutoController.controller_for_model(record.class)
      attributes = controller ? controller.table_attributes : record.class.column_names
      attributes.each_with_object({ id: record.id, type: record.class.name }) do |attribute, json|
        if (association = Fusion::Agent::Conversational.belongs_to_behind(record.class, attribute))
          associated = record.public_send(association.name)
          json[association.name] = associated && agent_tool_record_display(associated)
        else
          json[attribute] = record.public_send(attribute)
        end
      end
    end

    # The show page's tabs, as data: each has_many the resource's controller doesn't
    # ignore, as references capped at the first ten with the true count alongside —
    # enough to answer relationship questions without flooding the context.
    AGENT_TOOL_CHILDREN_LIMIT = 10

    def agent_tool_record_children(record)
      controller = AutoController.controller_for_model(record.class)
      ignored = controller ? controller.ignore_has_many.map(&:to_sym) : []
      children = record.class.reflect_on_all_associations(:has_many)
        .reject { |reflection| ignored.include?(reflection.name) }
        .index_with do |reflection|
          related = record.public_send(reflection.name)
          { count: related.count,
            records: related.first(AGENT_TOOL_CHILDREN_LIMIT).map { |child| agent_tool_record_display(child) } }
        end.transform_keys(&:name)
      children.any? ? { related: children } : {}
    end

    # How this engager names a record in conversation. Falls through to the app-wide
    # convention (Fusion::Agent.record_reference — plain display names unless the app
    # wires something richer, like mention tokens); an engager that names records
    # differently from the rest of its app overrides.
    def agent_tool_record_display(record)
      Fusion::Agent.record_reference.call(record)
    end
end
