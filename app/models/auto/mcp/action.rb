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
      CARRIED = %w[ HTTP_AUTHORIZATION HTTP_HOST SERVER_NAME SERVER_PORT rack.url_scheme HTTPS REMOTE_ADDR HTTP_X_FORWARDED_FOR
        HTTP_X_FORWARDED_HOST HTTP_X_FORWARDED_PORT HTTP_X_FORWARDED_PROTO HTTP_X_FORWARDED_SSL action_dispatch.request_id ].freeze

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
            [ route, controller ] if controller.is_a?(Class) && controller < AutoController && route.verb == VERBS[action]
          end
        end
        private_class_method :routed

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
          inputSchema: { type: "object", properties: arguments, required: arguments.keys & %i[ resource id ] },
          annotations: { readOnlyHint: !writes?, destructiveHint: name.in?(%i[ update destroy ]) } }
      end

      def call(given, env)
        resource = resources.find { |offering| offering.name == given["resource"] }
        return refused("#{name} takes one of these resources: #{resources.map(&:name).to_sentence}.") unless resource

        status, headers, body = Rails.application.routes.call(request_for(resource, given, env))
        text = +""
        body.each { |part| text << part }
        body.close if body.respond_to?(:close)

        result(status, headers, text, page: given.fetch("page", 1).to_i)
      rescue ActiveRecord::RecordNotFound => error
        refused "There is no such #{(error.model&.safe_constantize || resource.controller.model).model_name.human.downcase}, or you may not see it."
      rescue ActionController::UrlGenerationError
        refused "#{name} of #{resource.name} needs #{[ ("id" if arguments.key?(:id)), ("parent_id" if resource.parent) ].compact.to_sentence}."
      rescue ActionController::BadRequest => error
        refused error.message
      end

      private
        def arguments
          nested = resources.select(&:parent).map(&:name)

          { resource: { type: "string", enum: resources.map(&:name), description: "The resource, by name." },
            parent_id: ({ type: "string", description: "The id of the record that a nested resource belongs to. Needed by #{nested.to_sentence}." } if nested.any?),
            id: ({ type: "string", description: "The record's id, from index." } if name.in?(%i[ show update destroy ])),
            attributes: ({ type: "object", description: "The attributes to set, named as show returns them." } if name.in?(%i[ create update ])),
            query: ({ type: "string", description: "Text to match, such as all or part of a name." } if name == :index),
            page: ({ type: "integer", description: "The page of results, from 1." } if name == :index) }.compact
        end

        def request_for(resource, given, env)
          path = resource.path_to(name, id: given["id"], parent_id: given["parent_id"], **(name == :index ? { q: given["query"], page: given["page"] } : {}))
          options = { method: VERBS.fetch(name), "HTTP_ACCEPT" => "application/json" }
          options.merge!(input: (given["attributes"] || {}).to_json, "CONTENT_TYPE" => "application/json") if arguments.key?(:attributes)

          Rails.application.env_config.merge(Rack::MockRequest.env_for(path, options)).merge(env.slice(*CARRIED))
        end

        def result(status, headers, text, page:)
          case status
          when 200, 201
            records = JSON.parse(text)
            answered(name == :index ? { records: records, next_page: (page + 1 if headers["link"] || headers["Link"]) } : records)
          when 204 then answered({ destroyed: true })
          when 401 then refused "Your access token may only read."
          when 403 then refused JSON.parse(text)["error"]
          when 404 then refused "There is no such record, or you may not see it."
          when 422 then answered({ errors: JSON.parse(text) }, error: true)
          else refused "The application could not do that."
          end
        end

        def answered(body, error: false) = { content: [ { type: "text", text: body.to_json } ], isError: error }
        def refused(reason) = answered({ error: reason }, error: true)
    end
  end
end
