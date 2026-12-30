module Auto
  module Mcp
    Resource = Data.define(:name, :controller, :parent, :actions) do
      def self.all
        routed.group_by { |route, controller| [ controller, (route.required_parts - [ :id ]).first ] }.filter_map do |(controller, parent), routes|
          offered = routes.map { |route, _| route.defaults[:action].to_sym }.uniq & controller.mcp_actions
          named = routes.map(&:first).select(&:name)
          name = (named.find { |route| route.defaults[:action].in?(%w[ index create ]) } || named.first)&.name
          new(name: name, controller: controller, parent: parent, actions: offered) if name && offered.any?
        end
      end

      def self.routed
        Rails.application.routes.routes.filter_map do |route|
          controller = "#{route.defaults[:controller]}_controller".camelize.safe_constantize if route.defaults[:controller]
          action = route.defaults[:action]&.to_sym
          [ route, controller ] if controller.is_a?(Class) && controller < AutoController && route.verb == Action::VERBS[action]
        end
      end
      private_class_method :routed

      def offers?(action) = actions.include?(action)

      def path_to(action, id: nil, parent_id: nil, **query)
        Rails.application.routes.url_for(controller: "/#{controller.controller_path}", action: action, format: :json, only_path: true,
          params: query.compact, **{ id: id, parent => parent_id }.compact.transform_values(&:to_s))
      end
    end
  end
end
