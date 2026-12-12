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

  def self.provided_tool_specs = Fusion::Agent::Engagable.provided_tool_specs

  # What the agent tells the user once it has proposed a form. It travels in the
  # proposal tool's result, not the agent's standing rules, so the instruction to
  # announce a form reaches the model only after a form exists. As a standing rule it
  # was followed with no form behind it: the agent told the user a form was waiting
  # that it had never proposed.
  PROPOSAL_ANNOUNCEMENT = "Tell the user the form is below the conversation and what you " \
    "pre-filled; they may adjust anything before submitting. You cannot submit it; only " \
    "they can, and only their next message resolves it."

  # The same, for an agent outside a conversation, which is given a link to the form.
  LINK_ANNOUNCEMENT = "Give the user this link. It opens the form in the application, " \
    "pre-filled; they may adjust anything before saving. Nothing is saved until they " \
    "save it, and you cannot."

  # A form is pre-filled from its address, and a server refuses a long one: Puma at
  # 10,240 bytes of query string, and many proxies at 8,192 bytes of request line.
  FORM_PATH_LIMIT = 8_000
  DRAFT_TOO_LONG = "That draft is too long to pre-fill a form. Leave out the longest " \
    "text, or shorten it, and tell the user what to add to the form themselves."

  # The attributes a generated form-proposal tool accepts: the resource's own permit
  # list, read from its auto-controller — the same filter that bounds the form
  # submission bounds what a proposer can pre-fill.
  def self.form_attributes_for(model, controller: AutoController.controller_for_model(model))
    if controller
      controller.permitted_attributes
    else
      model.column_names.map(&:to_sym) - %i[id created_at updated_at]
    end
  end

  # A field of the one child record a form writes through accepts_nested_attributes_for,
  # such as an invoice's billing contact. A tool's params hold no objects, so the tool
  # offers the field under a flat name and the form receives it under the child's key.
  NestedField = Data.define(:association, :attribute) do
    def param = :"#{association.name}_#{attribute}"
    def nested_key = :"#{association.name}_attributes"

    # The parent's column that chooses an existing record as the child.
    def foreign_key = (association.foreign_key.to_sym if association.belongs_to?)
  end

  # Those attributes as params the model can fill in without guessing: an enum names
  # the values it accepts, a column's type stops every field claiming to be text, and
  # a foreign key says it wants an id and where ids come from. All read off the model,
  # so a resource that gains a column or a status describes itself with no edit here.
  # An attribute of the resource's own keeps a name it shares with a nested field.
  def self.form_param_specs_for(model, plural, proposed: false, findable: [], controller: AutoController.controller_for_model(model))
    subject = proposed ? "The proposed new" : "The #{plural.singularize.humanize.downcase}'s"
    attributes = form_attributes_for(model, controller: controller)

    own = attributes.index_with do |attribute|
      form_param_spec(model, attribute, "#{subject} #{attribute.to_s.humanize.downcase}", findable)
    end
    nested = nested_form_fields_for(model, controller, changing: proposed).to_h do |field|
      spec = form_param_spec(field.association.klass, field.attribute, "#{subject} #{field.param.to_s.humanize.downcase}", findable)
      spec[:desc] += ". Ignored when #{field.foreign_key} is passed" if attributes.include?(field.foreign_key)
      [ field.param, spec ]
    end
    own.merge(nested) { |_param, own_spec, _nested_spec| own_spec }
  end

  # The tool's flat params as the form takes them: each nested field goes under its
  # child's key. A child chosen by its id takes no nested fields: given both, Rails
  # builds a new child from the fields in place of the one chosen.
  def self.form_params_for(model, attributes, changing: false, controller: AutoController.controller_for_model(model))
    own = form_attributes_for(model, controller: controller)
    nested = nested_form_fields_for(model, controller, changing: changing).index_by(&:param).except(*own)

    attributes.each_with_object({}) do |(name, value), params|
      field = nested[name]
      if field.nil?
        params[name] = value
      elsif !(own.include?(field.foreign_key) && attributes[field.foreign_key].present?)
        (params[field.nested_key] ||= {})[field.attribute] = value
      end
    end
  end

  # Only where the form is the application's own: Fusion's form renders no child's
  # fields, so a value the agent filled would be lost on saving after the agent said
  # it was filled.
  def self.nested_form_fields_for(model, controller, changing: false)
    return [] unless controller&.form_replaced?(changing ? :edit : :new)

    nested_form_fields(model, controller.nested_attributes, changing: changing)
  end

  # Only a child the model accepts nested attributes for: a hash in permit: also
  # permits the keys of a JSON column. Only a single child: flat params cannot hold a
  # list of children. In a change, only a child its parent updates in place: Rails
  # replaces any other when the edit form loads, before the user has agreed to anything.
  # Two fields whose flat names are the same are both left out, since one param cannot
  # fill both: billing's contact_name and billing_contact's name.
  def self.nested_form_fields(model, nested_permits, changing: false)
    fields = nested_permits.flat_map(&:to_a).flat_map do |key, attributes|
      association = model.reflect_on_association(key.to_s.delete_suffix("_attributes")) if key.to_s.end_with?("_attributes")
      accepted = association && model.nested_attributes_options[association.name]
      offered = accepted && !association.collection? && !association.polymorphic? &&
        (!changing || accepted[:update_only])

      if offered
        names = Array(attributes).select { |attribute| attribute.is_a?(Symbol) || attribute.is_a?(String) }
        (names.map(&:to_sym) - %i[ id _destroy ]).map { |attribute| NestedField.new(association, attribute) }
      else
        []
      end
    end

    fields.uniq.group_by(&:param).values.select(&:one?).flatten
  end

  def self.form_param_spec(model, attribute, described, findable)
    spec = { required: false, desc: form_param_description(model, attribute, described, findable) }
    if (values = model.defined_enums[attribute.to_s])
      spec[:enum] = values.keys
    elsif (type = form_param_type(model, attribute))
      spec[:type] = type
    end
    spec
  end

  # A foreign key is the one attribute the model cannot reason its way to, so it says
  # it holds an id — and names the tool that hands them out, but only where the engager
  # granted that find: pointing at a tool the agent hasn't got invites a made-up call.
  def self.form_param_description(model, attribute, described, findable)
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
    Auto::ModelIntrospection.belongs_to_behind(model, attribute)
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

      def provide_agent_new_proposal_tool(plural, scope)
        singular = plural.singularize
        define_method "new_#{singular}" do |**attributes|
          model = instance_exec(&scope).klass
          draft_agent_form("new_#{singular}_path", [],
            { model.model_name.param_key => Fusion::Agent::Conversational.form_params_for(model, attributes.compact) },
            form: "the new #{singular.humanize.downcase} form, pre-filled " \
              "for the user to review and submit",
            description: "the new #{singular.humanize.downcase}",
            proposing: :creation, subject_type: model.name)
        end
        Fusion::Agent::Engagable.provided_tool_specs["new_#{singular}"] = -> {
          { description: "Put a pre-filled new-#{singular.humanize.downcase} form in " \
              "front of the user to review and create. It appears beneath the " \
              "conversation; the user may adjust it before submitting. You cannot submit it.",
            description_outside_conversation: "Draft a new #{singular.humanize.downcase}. Returns a link " \
              "to the application's own form, pre-filled, for the user to open, adjust and " \
              "save. Nothing is saved until they save it; you cannot.",
            params: Fusion::Agent::Conversational.form_param_specs_for(
              agent_tool_model(plural), plural, findable: agent_tool_find_scopes.keys) } }
      end

      def provide_agent_edit_proposal_tool(plural, scope)
        singular = plural.singularize
        define_method "edit_#{singular}" do |id:, **attributes|
          record = instance_exec(&scope).find(id)
          draft_agent_form("edit_#{singular}_path", [ record ],
            { record.model_name.param_key => Fusion::Agent::Conversational.form_params_for(
              self.class.agent_tool_model(plural), attributes.compact, changing: true) },
            form: "the edit form for #{agent_tool_record_display(record)}, " \
              "pre-filled with the change for the user to review and submit",
            description: "the change to", proposing: :change, subject: record)
        end
        Fusion::Agent::Engagable.provided_tool_specs["edit_#{singular}"] = -> {
          { description: "Put a #{singular.humanize.downcase}'s edit form in front of " \
              "the user, pre-filled with a proposed change over their current details. " \
              "Pass only the fields being changed. The user may adjust it before " \
              "submitting; you cannot submit it.",
            description_outside_conversation: "Draft a change to a #{singular.humanize.downcase}. " \
              "Returns a link to its edit form in the application, pre-filled with the " \
              "change over its current details, for the user to open, adjust and save. " \
              "Pass only the fields being changed. Nothing is saved until they save it; " \
              "you cannot.",
            params: { id: "The #{singular.humanize.downcase}'s id, from find_#{plural}" }
              .merge(Fusion::Agent::Conversational.form_param_specs_for(
                agent_tool_model(plural), plural, proposed: true, findable: agent_tool_find_scopes.keys)) } }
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

  # While the block runs, the tools answer a caller outside a conversation, which can
  # show no form and follow no mention: a draft and a found record come as links under base_url.
  def with_agent_tool_links(base_url)
    @agent_tool_link_base = base_url
    yield
  ensure
    @agent_tool_link_base = nil
  end

  private
    def agent_tool_record_json(record)
      if @agent_tool_link_base && (path = agent_tool_record_path(record))
        super.merge(url: "#{@agent_tool_link_base}#{path}")
      else
        super
      end
    end

    # Nil when no page shows the record, as for a model with only nested controllers.
    def agent_tool_record_path(record)
      controller = AutoController.controller_for_model(record.class) || AutoController.controller_for_model(record.class.base_class)

      if controller
        Rails.application.routes.url_for(controller: "/#{controller.controller_path}", action: :show,
          id: record.to_param, only_path: true, **agent_tool_url_options)
      else
        Rails.application.routes.url_helpers.polymorphic_path(record, **agent_tool_url_options)
      end
    rescue ActionController::UrlGenerationError, NoMethodError
      nil
    end

    def draft_agent_form(route, route_arguments, form_params, form:, **proposal)
      inline = @agent_tool_link_base ? {} : { inline: 1 }
      path = Rails.application.routes.url_helpers.public_send(
        route, *route_arguments, **agent_tool_url_options, **inline, **form_params)

      if path.bytesize > FORM_PATH_LIMIT
        raise ArgumentError, DRAFT_TOO_LONG
      elsif @agent_tool_link_base
        { link: "#{@agent_tool_link_base}#{path}", next: LINK_ANNOUNCEMENT }
      else
        propose_agent_form(path, **proposal)
        { proposed: form, next: PROPOSAL_ANNOUNCEMENT }
      end
    end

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
end
