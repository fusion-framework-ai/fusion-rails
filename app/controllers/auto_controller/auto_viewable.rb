class AutoController
  module AutoViewable
    extend ActiveSupport::Concern

    included do
      helper_method :resource, :resources, :permitted_attributes,
                    :table_attributes, :cancel_url, :parent_record, :pagination,
                    :record_path_for
    end

    class_methods do
      # A controller of the app's own that renders the auto views. It takes the
      # options of has_auto_controller; the actions it offers are the ones it
      # defines, unless `only:` says otherwise.
      def has_auto_views(model:, name: nil, only: nil, sidebar: true, **options)
        include AutoController::Parameterizable
        layout "auto"

        self.model = model
        self.display_name = name
        self.auto_actions = only&.map(&:to_sym)
        self.sidebar = sidebar
        options.each do |option, value|
          raise ArgumentError, "#{self.name}: has_auto_views takes no #{option}: option" unless respond_to?(:"#{option}=")

          public_send(:"#{option}=", option == :includes ? Array.wrap(value) : value)
        end
        self.typeahead_belongs_to = Auto::ModelIntrospection.typeahead_associations(model, typeahead_belongs_to, parent_model: parent_model)
      end
    end

    private

    def _prefixes
      super | ["auto"]
    end

    def render(...)
      assign_auto_view_vars
      super
    end

    def default_render
      render action_name.to_sym
    rescue ActionView::MissingTemplate
      super
    end

    def assign_auto_view_vars
      @resource ||= instance_variable_get(:"@#{model.model_name.element}")
      @resources ||= instance_variable_get(:"@#{model.model_name.element.pluralize}")
      @pagination ||= auto_pagination if action_name == "index"
    end

    def auto_pagination
      { current_page: 1, per_page: @resources&.size || 0, has_prev: false, has_next: false, total_count: @resources&.size || 0 }
    end

    def resource
      @resource
    end

    def resources
      @resources
    end

    def pagination
      @pagination
    end

    def parent_record
      nil
    end

    def record_path_for(record, parent: nil)
      url_for(action: :show, id: record)
    rescue ActionController::UrlGenerationError
      nil
    end
  end
end
