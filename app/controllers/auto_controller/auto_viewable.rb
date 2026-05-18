class AutoController
  module AutoViewable
    extend ActiveSupport::Concern

    included do
      helper_method :resource, :resources, :permitted_attributes,
                    :table_attributes, :cancel_url, :parent_record, :pagination,
                    :record_path_for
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
      render "auto/#{action_name}"
    rescue ActionView::MissingTemplate
      super
    end

    def assign_auto_view_vars
      @resource  ||= instance_variable_get(:"@#{model.model_name.element}")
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
