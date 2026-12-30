module Auto
  # Where an MCP client, such as Claude, calls the actions that models offer with
  # `has_auto_controller mcp:`. A client is offered index, show, create, update and
  # destroy, and names the resource by its Rails route name, such as invoices. Each
  # call is the JSON request an API client would send for that action, handed to the
  # router with the client's access token, so the auto controller answers it with its
  # own sign-in, scope, policy and permitted attributes.
  class McpController < ActionController::API
    include ActionController::HttpAuthentication::Token::ControllerMethods

    # Set in the Rack environment of the request handed on, for AutoController::Api to read.
    CALL = "fusion.mcp_call".freeze
    PROTOCOL_VERSIONS = %w[ 2025-11-25 2025-06-18 2025-03-26 2024-11-05 ].freeze
    VERBS = { index: "GET", show: "GET", create: "POST", update: "PATCH", destroy: "DELETE" }.freeze
    WRITES = %i[ create update destroy ].freeze
    DESCRIPTIONS = {
      index: "Find the records of a resource, a page at a time.",
      show: "Show one record of a resource, with all its attributes.",
      create: "Create a record of a resource.",
      update: "Change a record of a resource.",
      destroy: "Delete a record of a resource."
    }.freeze
    # Where the application is, as the client's own request found it, for the URLs in a record.
    FORWARDED = %w[ HTTP_HOST SERVER_NAME SERVER_PORT rack.url_scheme HTTPS REMOTE_ADDR HTTP_X_FORWARDED_FOR
      HTTP_X_FORWARDED_HOST HTTP_X_FORWARDED_PORT HTTP_X_FORWARDED_PROTO HTTP_X_FORWARDED_SSL action_dispatch.request_id ].freeze

    before_action :require_an_access_token

    # One JSON-RPC message. A message with no id is a notification, which gets no answer.
    def create
      message = JSON.parse(request.raw_post)
      return head :accepted unless message.is_a?(Hash) && message.key?("id")

      render json: { jsonrpc: "2.0", id: message["id"] }.merge(answer(message["method"], message["params"] || {}))
    rescue JSON::ParserError
      render json: { jsonrpc: "2.0", id: nil, error: { code: -32700, message: "Parse error" } }, status: :bad_request
    end

    # A client may ask here for a stream of the server's own messages. This server sends none.
    def show
      head :method_not_allowed
    end

    private
      def require_an_access_token
        @access_token = authenticate_with_http_token { |token, _options| User::AccessToken.find_by(token: token) }
        return if @access_token

        # Tells a client where to learn how to sign a user in, when the application has OAuth.
        challenge = [ %(scope="#{(resources.values.flat_map(&:actions) & WRITES).any? ? "read write" : "read"}") ]
        challenge << %(resource_metadata="#{oauth_protected_resource_url(path: "mcp")}") if respond_to?(:oauth_protected_resource_url)
        response.headers["WWW-Authenticate"] = "Bearer #{challenge.join(", ")}"
        render json: { error: "Send one of your access tokens as Authorization: Bearer <token>." }, status: :unauthorized
      end

      def answer(method, params)
        case method
        when "initialize"
          version = PROTOCOL_VERSIONS.include?(params["protocolVersion"]) ? params["protocolVersion"] : PROTOCOL_VERSIONS.first
          { result: { protocolVersion: version, capabilities: { tools: {} }, serverInfo: { name: application_name.parameterize, title: application_name, version: "1" } } }
        when "ping" then { result: {} }
        when "tools/list" then { result: { tools: actions.map { |action| tool(action) } } }
        when "tools/call"
          action = params["name"].to_s.to_sym
          actions.include?(action) ? { result: call(action, params["arguments"] || {}) } : { error: { code: -32602, message: "Unknown tool: #{params["name"]}" } }
        else { error: { code: -32601, message: "Method not found" } }
        end
      end

      def application_name
        (Rails.application.class.module_parent_name || Rails.application.class.name).titleize
      end

      Resource = Data.define(:controller, :parent, :actions)

      # The routed auto controllers that offer an action, by Rails route name:
      # invoices, or invoice_line_items for the line items nested under an invoice.
      def resources
        @resources ||= routed.group_by { |route, controller| [ controller, (route.required_parts - [ :id ]).first ] }.filter_map do |(controller, parent), routes|
          offered = routes.map { |route, _| route.defaults[:action].to_sym }.uniq & controller.mcp_actions
          named = routes.map(&:first).select(&:name)
          name = (named.find { |route| route.defaults[:action].in?(%w[ index create ]) } || named.first)&.name
          [ name, Resource.new(controller: controller, parent: parent, actions: offered) ] if name && offered.any?
        end.to_h
      end

      def routed
        Rails.application.routes.routes.filter_map do |route|
          controller = "#{route.defaults[:controller]}_controller".camelize.safe_constantize if route.defaults[:controller]
          action = route.defaults[:action]&.to_sym
          [ route, controller ] if controller.is_a?(Class) && controller < AutoController && route.verb == VERBS[action]
        end
      end

      # A token that may only read is not offered an action that writes.
      def actions
        VERBS.keys.select do |action|
          resources.values.any? { |resource| resource.actions.include?(action) } && (@access_token.permission_write? || WRITES.exclude?(action))
        end
      end

      def tool(action)
        offering = resources.select { |_name, resource| resource.actions.include?(action) }
        nested = offering.select { |_name, resource| resource.parent }.keys

        properties = { resource: { type: "string", enum: offering.keys, description: "The resource, by name." } }
        properties[:parent_id] = { type: "string", description: "The id of the record that a nested resource belongs to. Needed by #{nested.to_sentence}." } if nested.any?
        properties[:id] = { type: "string", description: "The record's id, from index." } if action.in?(%i[ show update destroy ])
        properties[:attributes] = { type: "object", description: "The attributes to set, named as show returns them." } if action.in?(%i[ create update ])
        if action == :index
          properties[:query] = { type: "string", description: "Text to match, such as all or part of a name." }
          properties[:page] = { type: "integer", description: "The page of results, from 1." }
        end

        { name: action, description: DESCRIPTIONS.fetch(action),
          inputSchema: { type: "object", properties: properties, required: [ :resource, (:id if properties.key?(:id)) ].compact },
          annotations: { readOnlyHint: WRITES.exclude?(action), destructiveHint: action.in?(%i[ update destroy ]) } }
      end

      def call(action, arguments)
        resource = resources[arguments["resource"]]
        return refused("#{action} takes one of these resources: #{resources.select { |_name, known| known.actions.include?(action) }.keys.to_sentence}.") unless resource&.actions&.include?(action)

        status, headers, body = Rails.application.routes.call(environment(action, resource, arguments))
        text = +""
        body.each { |part| text << part }
        body.close if body.respond_to?(:close)

        result(action, arguments, status, headers, text)
      rescue ActiveRecord::RecordNotFound => error
        refused "There is no such #{(error.model&.safe_constantize || resource.controller.model).model_name.human.downcase}, or you may not see it."
      rescue ActionController::UrlGenerationError
        refused "#{action} of #{arguments["resource"]} needs #{[ ("id" unless action.in?(%i[ index create ])), ("parent_id" if resource.parent) ].compact.to_sentence}."
      rescue ActionController::BadRequest => error
        refused error.message
      end

      def environment(action, resource, arguments)
        ids = { id: arguments["id"], resource.parent => arguments["parent_id"] }.compact.transform_values(&:to_s)
        query = action == :index ? { q: arguments["query"], page: arguments["page"] }.compact : {}
        path = Rails.application.routes.url_for(controller: "/#{resource.controller.controller_path}", action: action,
          format: :json, only_path: true, params: query, **ids)

        options = { method: VERBS.fetch(action), "HTTP_ACCEPT" => "application/json", "HTTP_AUTHORIZATION" => request.authorization }
        options.merge!(input: (arguments["attributes"] || {}).to_json, "CONTENT_TYPE" => "application/json") if action.in?(%i[ create update ])

        Rails.application.env_config.merge(Rack::MockRequest.env_for(path, options)).merge(request.env.slice(*FORWARDED)).merge(CALL => true)
      end

      def result(action, arguments, status, headers, text)
        case status
        when 200, 201
          records = JSON.parse(text)
          following = headers["link"] || headers["Link"]
          answered(action == :index ? { records: records, next_page: (arguments.fetch("page", 1).to_i + 1 if following) } : records)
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
