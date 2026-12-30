module AutoControllable
  extend ActiveSupport::Concern

  class_methods do
    def has_nested_auto_controllers(for_parents:, **options)
      for_parents.each { |parent_model| has_nested_auto_controller(parent_model, **options) }
    end

    def has_nested_auto_controller(parent_model, path: nil, only: nil, **options)
      name_relative_to(parent_model) if module_parent == parent_model
      options[:scope] ||= -> { parent_model }
      options[:controller_name] ||= "#{parent_model.name.pluralize}::#{name.demodulize.pluralize}Controller"
      options[:after_save_redirect_to] ||= :parent

      # The child nests under the parent's routes by its model name, and links and
      # redirects to the parent there. A parent whose auto controllers all have a
      # controller_name: leaves nothing to answer them.
      parent_controller = "#{parent_model.name.pluralize}Controller"
      declared = parent_model.root_auto_controller_names
      if declared.any? && declared.exclude?(parent_controller)
        raise ArgumentError, "#{name}: has_nested_auto_controller #{parent_model.name} needs #{parent_controller}, " \
          "and #{parent_model.name} declares only #{declared.to_sentence}. Declare has_auto_controller on #{parent_model.name} " \
          "without controller_name:; name: and path: rename its pages."
      end

      parent_resource = parent_model.model_name.route_key.to_sym
      child_resource = model_name.route_key.to_sym
      mod = parent_model.name.pluralize.underscore

      child_controller = name.demodulize.tableize
      controller_option = child_controller != child_resource.to_s ? child_controller : nil

      AutoController.register_root_route(name: parent_resource)
      AutoController.register_nested_route(parent_resource, name: child_resource, mod: mod, controller: controller_option, path: path, only: only, owner: name)

      has_auto_controller(**options, only: only, sidebar: false, _skip_route_registration: true, _parent_model: parent_model)
    end

    def has_auto_controller(model: self, name: nil, submit_label: nil, scope: nil, parent_scope: nil, authorized_by_parent: nil, permit: nil, key_attributes: [], includes: [], field_groups: nil, render_as_badge: [], ignore_has_many: [], ignore_belongs_to: [], typeahead_belongs_to: [], allow_unauthenticated: [], after_save_redirect_to: :show, sidebar: true, searchable: false, scoped_views: false, include_concerns: [], controller_name: nil, layout: nil, path: nil, only: nil, api: nil, mcp: nil, _skip_route_registration: false, _parent_model: nil)
      custom_controller_name = controller_name.present?
      controller_name ||= "#{model.name.pluralize}Controller"
      api = auto_api_style(api)
      mcp_actions = auto_mcp_actions(mcp, only)
      typeahead_belongs_to = Auto::ModelIntrospection.typeahead_associations(model, typeahead_belongs_to, parent_model: _parent_model)

      controller_class = Class.new(AutoController) do
        self.model = model
        self.api = api
        self.mcp_actions = mcp_actions
        # Rails' own wrapper folds a flat JSON body by column name, which loses an
        # aggregation (a money column) and any virtual attribute. Api folds by what
        # the form permits instead.
        wrap_parameters false if api
        self.display_name = name
        self.submit_label = submit_label
        self.scope = scope
        self.parent_scope = parent_scope
        self.authorized_by_parent = authorized_by_parent
        self.permit = permit
        self.after_save_redirect_to = after_save_redirect_to
        self.key_attributes = key_attributes
        self.includes = Array.wrap(includes)
        self.field_groups = field_groups
        self.render_as_badge = render_as_badge
        self.ignore_has_many = ignore_has_many
        self.ignore_belongs_to = ignore_belongs_to
        self.typeahead_belongs_to = typeahead_belongs_to
        self.parent_model = _parent_model
        self.searchable = searchable
        self.scoped_views = scoped_views
        self.auto_actions = only&.map(&:to_sym)
        include AutoController::ParentAuthorizable if authorized_by_parent
        Array(include_concerns).each { |concern| include concern }
        layout(layout) if layout
      end

      controller_class.allow_unauthenticated = allow_unauthenticated if allow_unauthenticated.present?
      controller_class.sidebar = sidebar

      parts = controller_name.split("::")
      # Only inside each module: from a class, Ruby would also find a top-level constant of
      # the same name, and the controller would land where routing never looks.
      namespace = parts[0..-2].reduce(Object) do |mod, name|
        mod.const_defined?(name, false) ? mod.const_get(name, false) : mod.const_set(name, Module.new)
      end
      namespace.const_set(parts.last, controller_class)

      unless _skip_route_registration
        root_auto_controller_names << controller_name
        if custom_controller_name
          # A second controller for the same model: derive the route from the
          # controller name so it doesn't collide with the model-derived route.
          base = controller_name.delete_suffix("Controller")
          AutoController.register_root_route(name: base.underscore.tr("/", "_").to_sym, controller: base.underscore, path: path, only: only)
        else
          resource_name = model.model_name.route_key.to_sym
          controller_path = model.name.pluralize.underscore
          controller_option = controller_path != resource_name.to_s ? controller_path : nil

          AutoController.register_root_route(name: resource_name, controller: controller_option, path: path, only: only, owner: model.name)
        end
      end
    end

    # The controllers this model's own declarations route at the root, not under a parent.
    def root_auto_controller_names
      @root_auto_controller_names ||= []
    end

    private

    # Rails names Invoice::LineItem from its full name, so nesting it under invoices
    # names the invoice twice: invoice_invoice_line_items_path and
    # params[:invoice_line_item]. A model defined inside its parent is named relative
    # to it instead, as Rails names an engine's models. A top-level route already
    # registered under the full name moves to the relative one.
    def name_relative_to(parent_model)
      relative = ActiveModel::Name.new(self, parent_model)
      return if relative.route_key == model_name.route_key

      full_route_key = model_name.route_key.to_sym
      @_model_name = relative
      AutoController.rename_root_route(full_route_key, to: relative.route_key.to_sym)
    end

    # The JSON contract a resource exposes on its own routes: :simple, which true
    # means, or :jsonapi. Anything else is refused at boot.
    def auto_api_style(api)
      case api
      when nil, false then nil
      when true then :simple
      when *AutoController::API_STYLES then api
      else raise ArgumentError, "#{name}: api: takes true, :simple or :jsonapi, not #{api.inspect}"
      end
    end

    MCP_SHORTHANDS = { read_only: %i[ index show ], write_only: %i[ create update ], read_write: %i[ index show create update ] }.freeze

    # The actions a resource offers an MCP client as tools. A shorthand offers those of
    # its actions the controller has; an action named in only: must be one of them.
    # Anything else is refused at boot, and so is a declaration with no gem to serve it.
    def auto_mcp_actions(mcp, only)
      return [] if mcp.nil? || mcp == false

      offerable = AutoController::Api::ACTIONS.map(&:to_sym)
      routed = only ? only.map(&:to_sym) & offerable : offerable
      actions =
        case mcp
        when *MCP_SHORTHANDS.keys then MCP_SHORTHANDS.fetch(mcp) & routed
        when Hash then auto_mcp_actions_named(mcp, offerable, routed)
        else raise ArgumentError, "#{name}: mcp: takes :read_only, :read_write, :write_only or { only: [ ... ] }, not #{mcp.inspect}"
        end

      raise ArgumentError, "#{name}: mcp: #{mcp.inspect} offers no action, because only: leaves the controller none of them" if actions.empty?
      unless defined?(FusionMcp::Railtie)
        raise ArgumentError, %(#{name}: mcp: needs the fusion-mcp gem. Add gem "fusion-mcp" to the Gemfile.)
      end

      actions
    end

    def auto_mcp_actions_named(mcp, offerable, routed)
      unless mcp.keys == [ :only ]
        raise ArgumentError, "#{name}: mcp: takes :read_only, :read_write, :write_only or { only: [ ... ] }, not #{mcp.inspect}"
      end

      named = Array(mcp[:only]).map(&:to_sym)
      unless (pages = named - offerable).empty?
        raise ArgumentError, "#{name}: mcp: offers #{offerable.to_sentence}, not #{pages.to_sentence}"
      end
      unless (missing = named - routed).empty?
        raise ArgumentError, "#{name}: mcp: offers #{missing.to_sentence}, which the controller's only: leaves out"
      end

      named
    end
  end
end
