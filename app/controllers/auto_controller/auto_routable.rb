class AutoController
  module AutoRoutable
    extend ActiveSupport::Concern

    included do
      cattr_accessor :root_routes, default: []
      cattr_accessor :nested_routes, default: Hash.new { |h, k| h[k] = [] }
    end

    class_methods do
      def register_root_route(name:, controller: nil, path: nil, only: nil)
        upsert_route(root_routes, name:, controller:, path:, only:)
      end

      def register_nested_route(parent_name, name:, mod:, controller: nil, path: nil, only: nil)
        upsert_route(nested_routes[parent_name], name:, module: mod, controller:, path:, only:)
      end

      def draw_routes(router)
        Rails.autoloaders.main.eager_load_dir(Rails.root.join("app/models"))
        Rails.autoloaders.main.eager_load_dir(Rails.root.join("app/controllers"))

        routes = root_routes
        nested = nested_routes

        router.instance_exec do
          get "/fusion_global_search", to: "auto/search#index", as: :fusion_global_search
          get "/fusion_typeahead", to: "auto/typeahead#index", as: :fusion_typeahead
          get "/design_system", to: "auto/design_system#index", as: :design_system if Rails.env.development?

          routes.each do |route|
            children = nested[route[:name]]
            opts = route.slice(:controller, :path, :only)

            if children.present?
              resources(route[:name], **opts) do
                children.each do |child|
                  resources child[:name], **child.slice(:module, :controller, :path, :only)
                end
              end
            else
              resources(route[:name], **opts)
            end
          end
        end
      end

      private

      def upsert_route(collection, **attrs)
        existing = collection.find { |r| r[:name] == attrs[:name] }
        if existing
          existing.merge!(attrs.compact)
        else
          collection << attrs.compact
        end
      end
    end
  end
end
