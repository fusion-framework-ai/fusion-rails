class AutoController
  module Parameterizable
    extend ActiveSupport::Concern

    RESOURCE_ACTIONS = %i[ index show new create edit update destroy ].freeze

    included do
      @sidebar_controllers = []

      class_attribute :model, instance_writer: false
      class_attribute :scope, instance_writer: false
      class_attribute :parent_scope, instance_writer: false
      class_attribute :authorized_by_parent, instance_writer: false
      class_attribute :permit, instance_writer: false, default: nil
      class_attribute :after_save_redirect_to, instance_writer: false, default: :show
      class_attribute :key_attributes, instance_writer: false, default: []
      class_attribute :includes, instance_writer: false, default: []
      class_attribute :field_groups, instance_writer: false, default: nil
      class_attribute :render_as_badge, instance_writer: false, default: []
      class_attribute :sidebar_icon, instance_writer: false
      class_attribute :sidebar_group, instance_writer: false
      class_attribute :per_page, instance_writer: false, default: 20
      class_attribute :display_name, instance_writer: false, default: nil
      class_attribute :submit_label, instance_writer: false, default: nil
      class_attribute :ignore_has_many, instance_writer: false, default: []
      helper_method :resource_name, :resource_name_plural, :submit_label
      class_attribute :ignore_belongs_to, instance_writer: false, default: []
      # The belongs_to picked with a typeahead instead of a select. A polymorphic
      # one is a typeahead without being named.
      class_attribute :typeahead_belongs_to, instance_writer: false, default: []
      # The model a nested controller is reached through, set by
      # has_nested_auto_controller; nil for a controller at the root.
      class_attribute :parent_model, instance_writer: false
      class_attribute :searchable, instance_writer: false, default: false
      class_attribute :scoped_views, instance_writer: false, default: false
      # nil means every action the controller defines. A list restricts both the
      # routes drawn and the buttons offered — a view that linked to an undrawn
      # action would raise.
      class_attribute :auto_actions, instance_writer: false, default: nil
      # nil means HTML only. :simple answers JSON on the same routes (see Api).
      class_attribute :api, instance_writer: false, default: nil
      # The actions offered to an MCP client, which Auto::McpController serves at /mcp.
      class_attribute :mcp_actions, instance_writer: false, default: []
    end

    class_methods do
      # The actions the pages may offer a button for.
      def offered_actions
        auto_actions || action_methods.map(&:to_sym) & RESOURCE_ACTIONS
      end

      def allow_unauthenticated=(actions)
        allow_unauthenticated_access only: actions if actions.present?
      end

      def sidebar_controllers
        AutoController.instance_variable_get(:@sidebar_controllers)
      end

      def sidebar=(value)
        case value
        when Hash
          self.sidebar_icon = value[:icon]
          self.sidebar_group = value[:group]
          sidebar_controllers << self unless sidebar_controllers.include?(self)
        when true
          sidebar_controllers << self unless sidebar_controllers.include?(self)
        else
          sidebar_controllers.delete(self)
        end
      end

      # The attributes the form permits — public and class-level: consumers beyond
      # the request cycle (e.g. an agent library generating pre-fill tools bounded
      # by the same filter) read the contract without instantiating a controller.
      def permitted_attributes
        if permit
          permit.reject { |entry| entry.is_a?(Hash) } - parent_keys
        else
          excluded_fks = ignored_belongs_to_keys + parent_keys
          # inheritance_column is excluded for the same reason as id: an editable STI
          # type is a form field that changes a record's class.
          reserved = [ :id, :created_at, :updated_at, model.inheritance_column.to_sym ]
          # A password digest, a token or a key is never a field unless named.
          secret = Auto::ModelIntrospection.for(model).secret_columns
          attrs = model.column_names.map(&:to_sym) - reserved - excluded_fks - secret
          belongs_to_keys = model.reflect_on_all_associations(:belongs_to).map { |a| a.foreign_key.to_sym } - excluded_fks

          model.reflect_on_all_aggregations.each do |aggregation|
            mapped_columns = aggregation.mapping.map { |col, _| col.to_sym }
            attrs -= mapped_columns
            attrs << aggregation.name
          end

          attrs | belongs_to_keys
        end
      end

      # The nested attributes an explicit permit: names — `engagements_attributes: [ :summary ]`
      # for a form that writes a child through accepts_nested_attributes_for. Strong
      # params allow them; the form and the detail views render only the attributes.
      def nested_attributes
        permit.to_a.grep(Hash)
      end

      # Whether the form an action loads into a frame, :new or :edit, is the
      # application's own: a _form or _form_panel partial, or that action's inline
      # page, in its views. Fusion's form renders the attributes and no child's fields,
      # so only the application's form can show the nested attributes that permit: names.
      def form_replaced?(action)
        lookup = ActionView::LookupContext.new(view_paths, formats: [ :html ])
        prefixes = new.send(:_prefixes)
        fusion_views = File.join(FusionRails::Railtie::APP_PATH, "")

        { "form" => true, "form_panel" => true, "inline_#{action}" => false }.any? do |name, partial|
          template = lookup.find_all(name, prefixes, partial).first
          template && !template.identifier.start_with?(fusion_views)
        end
      end

      # The columns the index table shows — the resource's own display curation.
      def table_attributes
        key_attributes.present? ? key_attributes : permitted_attributes
      end

      # An ignored association's columns, the type column of a polymorphic one
      # included: a writable type alone would retarget the record to another class.
      def ignored_belongs_to_keys
        return [] if ignore_belongs_to.blank?
        ignored = ignore_belongs_to.map(&:to_sym)
        model.reflect_on_all_associations(:belongs_to)
             .select { |a| ignored.include?(a.name.to_sym) }
             .flat_map { |a| a.polymorphic? ? [ a.foreign_key.to_sym, a.foreign_type.to_sym ] : [ a.foreign_key.to_sym ] }
      end

      # The columns of the association a nested controller's URL decides. A form
      # that offered them would offer to move the record out of the collection the
      # controller reads and writes, and on create the collection's owner wins over
      # a submitted key anyway. They leave an explicit permit: too.
      def parent_keys
        return [] unless parent_model

        association = Auto::ModelIntrospection.parent_association_on(model, parent_model)
        return [] unless association

        keys = [ association.foreign_key.to_sym ]
        keys << association.foreign_type.to_sym if association.polymorphic?
        keys
      end
    end

    private

    def after_save_url
      case (destination = self.class.after_save_redirect_to)
      when :index
        url_for(action: :index)
      when :parent
        polymorphic_path(parent_record, tab: parent_tab)
      when Proc
        polymorphic_path(instance_exec(resource, &destination))
      else
        url_for(action: :show, id: resource)
      end
    end

    def cancel_url
      if resource.persisted?
        url_for(action: :show, id: resource)
      elsif parent_record
        polymorphic_path(parent_record, tab: parent_tab)
      elsif self.class.offered_actions.include?(:index)
        url_for(action: :index)
      else
        # A controller of the app's own with a form and no index has no list to
        # return to, so a cancelled form goes back where the user came from.
        request.referer.presence || "/"
      end
    end

    # A child that its controller only creates has no tab on the parent's page.
    def parent_tab
      collection_name_on(parent_record.class) if self.class.offered_actions.include?(:index)
    end

    # A type is choosable at birth and immutable after: new and create offer the
    # inheritance column when the model has descendants to choose among, and every
    # other action keeps the class-level exclusion.
    def permitted_attributes
      if action_name.in?(%w[ new create ]) && type_choices.any?
        [ model.inheritance_column.to_sym ] | self.class.permitted_attributes
      else
        self.class.permitted_attributes
      end
    end

    def permitted_params
      permitted_attributes + self.class.nested_attributes
    end

    def type_choices
      Auto::ModelIntrospection.for(model).type_choices
    end

    def table_attributes
      self.class.table_attributes
    end

    def resource_name
      self.class.display_name || model.model_name.human
    end

    def resource_name_plural
      self.class.display_name&.pluralize || model.model_name.human.pluralize
    end
  end
end
