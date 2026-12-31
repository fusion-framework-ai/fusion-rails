class AutoController
  module AutoRoutable
    extend ActiveSupport::Concern

    included do
      cattr_accessor :root_routes, default: []
      cattr_accessor :nested_routes, default: Hash.new { |h, k| h[k] = [] }
    end

    class_methods do
      # owner: is the model whose controller answers the route. A route registered only
      # so that a child can nest under it has none.
      def register_root_route(name:, controller: nil, path: nil, only: nil, owner: nil)
        upsert_route(root_routes, name:, controller:, path:, only:, owner:)
      end

      def register_nested_route(parent_name, name:, mod:, controller: nil, path: nil, only: nil, owner: nil)
        upsert_route(nested_routes[parent_name], name:, module: mod, controller:, path:, only:, owner:)
      end

      # A model renamed after its top-level route was registered, together with the
      # routes nested under it.
      def rename_root_route(from, to:)
        route = root_routes.find { |r| r[:name] == from }
        if route
          root_routes.delete(route)
          upsert_route(root_routes, **route, name: to)
        end
        nested_routes[to].concat(nested_routes.delete(from)) if nested_routes.key?(from)
      end

      def draw_routes(router)
        Rails.autoloaders.main.eager_load_dir(Rails.root.join("app/models"))
        Rails.autoloaders.main.eager_load_dir(Rails.root.join("app/controllers"))

        routes = root_routes
        nested = nested_routes

        router.instance_exec do
          get "/fusion_global_search", to: "auto/search#index", as: :fusion_global_search
          get "/fusion_typeahead", to: "auto/typeahead#index", as: :fusion_typeahead
          if AutoController.descendants.any? { |controller| controller.mcp_actions.any? }
            post "/mcp", to: "auto/mcp#create", as: :mcp, format: false, defaults: { format: :json }
            get "/mcp", to: "auto/mcp#index", format: false, defaults: { format: :json }
            get "/.well-known/oauth-protected-resource/mcp", to: "auto/mcp#show", as: :oauth_protected_resource, format: false
            get "/.well-known/oauth-authorization-server", to: "auto/mcp#show", format: false
          end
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
        if existing && existing[:owner] && attrs[:owner] && existing[:owner] != attrs[:owner]
          raise ArgumentError, "#{existing[:owner]} and #{attrs[:owner]} both route as #{attrs[:name]}. " \
            "Give one of them controller_name: or path:."
        end

        if existing
          existing.merge!(attrs.compact)
        else
          collection << attrs.compact
        end
      end
    end
  end
end
