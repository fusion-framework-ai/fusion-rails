# The record tools an engager grants its agents: find and show over the resources it
# names, generated from Active Record and each resource's auto-controller
# declarations, scoped to what the engager's `user` may see. Any engager grants
# them; a conversational one also grants the proposal tools, which put a form in
# the conversation.
module Fusion::Agent::Engagable::RecordTools
  extend ActiveSupport::Concern

  # The registry behind description-less uses_auto_tool grants: each
  # provides_agent_tool_crud_access_to declaration deposits a spec builder here, and
  # the agent side resolves it at first use (lazily, so models and routes are
  # loaded by then).
  def self.provided_tool_specs = @provided_tool_specs ||= {}

  class_methods do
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
    #   provides_agent_tool_crud_access_to :line_items, class_name: "Invoice::LineItem"
    #
    # A name finds its model as has_many does: :line_items on Invoice is
    # Invoice::LineItem if there is one, and LineItem if not. An explicit scope: or
    # class_name: is model-specific, so it goes with a single resource.
    #
    # only: defaults to the GET half of the resource, which is the doctrine itself —
    # :index finds; :new and :edit request the resource's own forms, pre-filled
    # through its permit filter and broadcast as proposals only the human can submit,
    # so they need a conversation to appear in and an engager that is not
    # conversational grants :index and :show. The write half (:create/:update/
    # :destroy — the agent executing directly) is deliberately unbuilt until a
    # ratification-artifact case needs it.
    def provides_agent_tool_crud_access_to(*resource_names, scope: nil, class_name: nil, only: nil)
      only ||= proposes_agent_forms? ? [ :index, :show, :new, :edit ] : [ :index, :show ]
      unless (unbuilt = only - [ :index, :show, :new, :edit ]).empty?
        raise ArgumentError,
          "provides_agent_tool_crud_access_to cannot grant #{unbuilt.inspect} — " \
          "only the GET half (:index, :show, :new, :edit) is built"
      end
      if (only & [ :new, :edit ]).any? && !proposes_agent_forms?
        raise ArgumentError,
          "#{name} grants :new or :edit, which put a form in a conversation — " \
          "include Fusion::Agent::Conversational, or grant only: [ :index, :show ]"
      end
      if scope && resource_names.many?
        raise ArgumentError,
          "an explicit scope: is model-specific — grant it one resource, or grant " \
          "several and let Fusion::Agent.default_tool_scope supply each model's scope"
      end
      if class_name && resource_names.many?
        raise ArgumentError, "class_name: names one model — grant it one resource"
      end

      resource_names.each do |resource_name|
        plural = resource_name.to_s
        agent_tool_class_names[plural] = class_name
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

    # The model behind a granted resource name, found when a tool first needs it, so
    # the models are loaded by then.
    def agent_tool_model(plural)
      class_name = agent_tool_class_names[plural]
      class_name ? class_name.constantize : compute_type(plural.classify)
    end

    private
      def proposes_agent_forms? = private_method_defined?(:propose_agent_form)

      def agent_tool_class_names = @agent_tool_class_names ||= {}

      # The declaration-less scope: the app's convention, resolved lazily so models
      # load at first tool use, and run on the engager exactly as an explicit
      # scope: lambda would be.
      def default_tool_scope_for(plural)
        -> { Fusion::Agent.default_tool_scope.call(self, self.class.agent_tool_model(plural)) }
      end

      def provide_agent_find_tool(plural, scope)
        define_method "find_#{plural}" do |query:|
          agent_tool_search(instance_exec(&scope), query)
            .limit(10).map { |record| agent_tool_record_json(record) }
        end
        Fusion::Agent::Engagable.provided_tool_specs["find_#{plural}"] = -> {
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
            agent_tool_search(instance_exec(&grant_scope), query)
              .limit(5).map { |record| agent_tool_record_json(record) }
          end
        end
        Fusion::Agent::Engagable.provided_tool_specs["find_anything"] = -> {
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
        Fusion::Agent::Engagable.provided_tool_specs["show_#{singular}"] = -> {
          { description: "Show a #{singular.humanize.downcase}'s full details and its " \
              "related records — use it to answer questions about its relationships, " \
              "hopping through the references in the result for anything deeper.",
            params: { id: "The #{singular.humanize.downcase}'s id, from find_#{plural}" } } }
      end
  end

  private
    # The search of the resource's own index: the columns of the records its list
    # shows beside each row are matched too, and a column a field policy withholds
    # from the engager's user is not. Tools run in jobs, where Current is unset, so
    # the user is named.
    def agent_tool_search(records, query)
      controller = AutoController.controller_for_model(records.klass)
      AutoController.search_in_scope(records.klass, records, query, through: controller&.includes || [], viewer: user)
    end

    # What the model sees for a found record: its id, its type and the reference to
    # write when naming it (agent_tool_record_display), plus the columns the
    # resource's own index table shows (key_attributes falling back to the permit
    # list) — chat parity with the index page and with the JSON API, which read the
    # same Auto::Representation. An association column resolves to the record's
    # reference rather than a bare foreign key, so "who does Ringo work for" is
    # already in the result.
    def agent_tool_record_json(record)
      # Read as the engager's user: a field policy holds in chat as on the page.
      representation = Auto::Representation.new(record, viewer: user)
      references = representation.references
      representation.attributes.each_with_object({ id: record.id, type: record.class.name, reference: agent_tool_record_display(record) }) do |(attribute, value), json|
        if (reflection = references.keys.find { |r| r.foreign_key.to_s == attribute.to_s })
          json[reflection.name] = references[reflection] && agent_tool_record_display(references[reflection])
        else
          json[attribute] = value
        end
      end
    end

    # The show page's tabs, as data: each has_many the resource's controller doesn't
    # ignore and the engager's user may view, as references capped at the first ten,
    # with the count of all that user may see alongside — enough to answer
    # relationship questions without flooding the context.
    AGENT_TOOL_CHILDREN_LIMIT = 10

    def agent_tool_record_children(record)
      controller = AutoController.controller_for_model(record.class)
      ignored = controller ? controller.ignore_has_many.map(&:to_sym) : []
      children = Auto::ModelIntrospection.collections_on(record.class, ignoring: ignored)
        .select { |reflection| AutoController::Authorizable.policy_defined?(reflection.klass) && reflection.klass.viewable_by?(user) }
        .index_with do |reflection|
          related = AutoController::Authorizable.visible_children(record, reflection, user)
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
