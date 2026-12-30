module Auto
  module Mcp
    class Action
      VERBS = { index: "GET", show: "GET", create: "POST", update: "PATCH", destroy: "DELETE" }.freeze
      WRITES = %i[ create update destroy ].freeze
      DESCRIPTIONS = {
        index: "Find the records of a resource, a page at a time.",
        show: "Show one record of a resource, with all its attributes.",
        create: "Create a record of a resource.",
        update: "Change a record of a resource.",
        destroy: "Delete a record of a resource."
      }.freeze
      # The client's access token, and the address it reached the application at, which a record's URLs carry.
      ENV_KEYS_CARRIED_INTO_A_CALL = %w[ HTTP_AUTHORIZATION HTTP_HOST SERVER_NAME SERVER_PORT rack.url_scheme HTTPS REMOTE_ADDR HTTP_X_FORWARDED_FOR
        HTTP_X_FORWARDED_HOST HTTP_X_FORWARDED_PORT HTTP_X_FORWARDED_PROTO HTTP_X_FORWARDED_SSL action_dispatch.request_id ].freeze

      Resource = Data.define(:name, :controller, :parent, :actions) do
        def self.all
          auto_controller_routes.group_by { |route, controller| [ controller, (route.required_parts - [ :id ]).first ] }.filter_map do |(controller, parent), routes|
            offered_actions = routes.map { |route, _| route.defaults[:action].to_sym }.uniq & controller.mcp_actions
            named_routes = routes.map(&:first).select(&:name)
            collection_route = named_routes.find { |route| route.defaults[:action].in?(%w[ index create ]) }
            route_name = (collection_route || named_routes.first)&.name
            new(name: route_name, controller: controller, parent: parent, actions: offered_actions) if route_name && offered_actions.any?
          end
        end

        def self.auto_controller_routes
          Rails.application.routes.routes.filter_map do |route|
            controller = "#{route.defaults[:controller]}_controller".camelize.safe_constantize if route.defaults[:controller]
            action = route.defaults[:action]&.to_sym
            [ route, controller ] if controller.is_a?(Class) && controller < AutoController && route.verb == VERBS[action]
          end
        end
        private_class_method :auto_controller_routes

        def offers?(action) = actions.include?(action)

        def path_to(action, id: nil, parent_id: nil, **query)
          Rails.application.routes.url_for(controller: "/#{controller.controller_path}", action: action, format: :json, only_path: true,
            params: query.compact, **{ id: id, parent => parent_id }.compact.transform_values(&:to_s))
        end
      end

      attr_reader :name, :resources

      def self.offered
        resources = Resource.all
        VERBS.keys.map { |name| new(name, resources.select { |resource| resource.offers?(name) }) }.select { |action| action.resources.any? }
      end

      def initialize(name, resources)
        @name, @resources = name, resources
      end

      def writes? = WRITES.include?(name)

      def as_json(*)
        { name: name, description: DESCRIPTIONS.fetch(name),
          inputSchema: { type: "object", properties: argument_schemas, required: argument_schemas.keys & %i[ resource id ] },
          annotations: { readOnlyHint: !writes?, destructiveHint: name.in?(%i[ update destroy ]) } }
      end

      def call(arguments, client_request_env)
        resource = resources.find { |offering_resource| offering_resource.name == arguments["resource"] }
        return error_result("#{name} takes one of these resources: #{resources.map(&:name).to_sentence}.") unless resource

        status, headers, body_parts = Rails.application.routes.call(request_env_for(resource, arguments, client_request_env))
        response_body = +""
        body_parts.each { |part| response_body << part }
        body_parts.close if body_parts.respond_to?(:close)

        result_of_response(status, headers, response_body, page: arguments.fetch("page", 1).to_i)
      rescue ActiveRecord::RecordNotFound => not_found
        missing_model = not_found.model&.safe_constantize || resource.controller.model
        error_result "There is no such #{missing_model.model_name.human.downcase}, or you may not see it."
      rescue ActionController::UrlGenerationError
        missing_ids = [ ("id" if argument_schemas.key?(:id)), ("parent_id" if resource.parent) ].compact
        error_result "#{name} of #{resource.name} needs #{missing_ids.to_sentence}."
      rescue ActionController::BadRequest => bad_request
        error_result bad_request.message
      end

      private
        def argument_schemas
          nested_resource_names = resources.select(&:parent).map(&:name)

          { resource: { type: "string", enum: resources.map(&:name), description: "The resource, by name." },
            parent_id: ({ type: "string", description: "The id of the record that a nested resource belongs to. Needed by #{nested_resource_names.to_sentence}." } if nested_resource_names.any?),
            id: ({ type: "string", description: "The record's id, from index." } if name.in?(%i[ show update destroy ])),
            attributes: ({ type: "object", description: "The attributes to set, named as show returns them." } if name.in?(%i[ create update ])),
            query: ({ type: "string", description: "Text to match, such as all or part of a name." } if name == :index),
            page: ({ type: "integer", description: "The page of results, from 1." } if name == :index) }.compact
        end

        def request_env_for(resource, arguments, client_request_env)
          search_and_page = name == :index ? { q: arguments["query"], page: arguments["page"] } : {}
          path = resource.path_to(name, id: arguments["id"], parent_id: arguments["parent_id"], **search_and_page)
          request_options = { method: VERBS.fetch(name), "HTTP_ACCEPT" => "application/json" }
          request_options.merge!(input: (arguments["attributes"] || {}).to_json, "CONTENT_TYPE" => "application/json") if argument_schemas.key?(:attributes)

          Rails.application.env_config.merge(Rack::MockRequest.env_for(path, request_options)).merge(client_request_env.slice(*ENV_KEYS_CARRIED_INTO_A_CALL))
        end

        def result_of_response(status, headers, response_body, page:)
          case status
          when 200, 201
            has_next_page = headers["link"] || headers["Link"]
            records = JSON.parse(response_body)
            result(name == :index ? { records: records, next_page: (page + 1 if has_next_page) } : records)
          when 204 then result({ destroyed: true })
          when 401 then error_result "Your access token may only read."
          when 403 then error_result JSON.parse(response_body)["error"]
          when 404 then error_result "There is no such record, or you may not see it."
          when 422 then result({ errors: JSON.parse(response_body) }, is_error: true)
          else error_result "The application could not do that."
          end
        end

        def result(payload, is_error: false) = { content: [ { type: "text", text: payload.to_json } ], isError: is_error }
        def error_result(message) = result({ error: message }, is_error: true)
    end
  end
end
