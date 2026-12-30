module Auto
  module Mcp
    class Resource
      attr_reader :name, :controller, :parent_key

      def self.all
        routes_to_offered_actions = Rails.application.routes.named_routes.map { |_name, route| route }.select do |route|
          route.defaults[:action].to_s.to_sym.in?(controller_of(route).try(:mcp_actions) || [])
        end

        routes_to_offered_actions.group_by { |route| [ controller_of(route), parent_key_of(route) ] }.map do |(controller, parent_key), routes|
          collection_route_or_member_route = routes.min_by { |route| route.required_parts.size }
          new(collection_route_or_member_route.name, controller, parent_key)
        end
      end

      def self.controller_of(route) = "#{route.defaults[:controller]}_controller".camelize.safe_constantize
      def self.parent_key_of(route) = (route.required_parts - [ :id ]).first
      private_class_method :controller_of, :parent_key_of

      def initialize(name, controller, parent_key)
        @name, @controller, @parent_key = name, controller, parent_key
      end

      def offers?(action) = controller.mcp_actions.include?(action.name)
      def nested? = parent_key.present?

      def path_to(action, id: nil, parent_id: nil, **query)
        Rails.application.routes.url_for(controller: "/#{controller.controller_path}", action: action.name, format: :json, only_path: true,
          params: query.compact, **{ id: id, parent_key => parent_id }.compact.transform_values(&:to_s))
      end
    end
  end
end
