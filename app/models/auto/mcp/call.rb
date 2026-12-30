module Auto
  module Mcp
    class Call
      ENV_KEYS_OF_THE_CLIENT_REQUEST = %w[ HTTP_AUTHORIZATION HTTP_HOST SERVER_NAME SERVER_PORT rack.url_scheme HTTPS REMOTE_ADDR HTTP_X_FORWARDED_FOR
        HTTP_X_FORWARDED_HOST HTTP_X_FORWARDED_PORT HTTP_X_FORWARDED_PROTO HTTP_X_FORWARDED_SSL action_dispatch.request_id ].freeze

      def initialize(action, arguments, client_request_env)
        @action, @arguments, @client_request_env = action, arguments, client_request_env
      end

      def result
        if resource.nil?
          error "#{@action.name} takes one of these resources: #{@action.resources.map(&:name).to_sentence}."
        elsif missing_ids.any?
          error "#{@action.name} of #{resource.name} needs #{missing_ids.to_sentence}."
        else
          result_of_response(*Rails.application.call(request_env))
        end
      end

      private
        def resource = @action.resources.find { |resource| resource.name == @arguments["resource"] }

        def missing_ids
          needed_ids = [ ("id" if @action.takes?(:id)), ("parent_id" if resource.nested?) ].compact
          needed_ids.reject { |id| @arguments[id].present? }
        end

        def request_env
          search_and_page = @action.takes?(:query) ? { q: @arguments["query"], page: @arguments["page"] } : {}
          path = resource.path_to(@action, id: @arguments["id"], parent_id: @arguments["parent_id"], **search_and_page)
          request_options = { method: @action.verb, "HTTP_ACCEPT" => "application/json" }
          request_options.merge!(input: (@arguments["attributes"] || {}).to_json, "CONTENT_TYPE" => "application/json") if @action.takes?(:attributes)

          Rack::MockRequest.env_for(path, request_options).merge(@client_request_env.slice(*ENV_KEYS_OF_THE_CLIENT_REQUEST))
        end

        def result_of_response(status, headers, body)
          response_text = body.enum_for(:each).to_a.join
          body.close if body.respond_to?(:close)

          case status
          when 200, 201
            next_page = @arguments.fetch("page", 1).to_i + 1 if headers["link"] || headers["Link"]
            content(@action.name == :index ? { records: JSON.parse(response_text), next_page: next_page } : JSON.parse(response_text))
          when 204 then content({ destroyed: true })
          when 403 then error JSON.parse(response_text)["error"]
          when 404 then error "There is no such record, or you may not see it."
          when 422 then content({ errors: JSON.parse(response_text) }, is_error: true)
          else error "The application could not do that."
          end
        end

        def content(payload, is_error: false) = { content: [ { type: "text", text: payload.to_json } ], isError: is_error }
        def error(message) = content({ error: message }, is_error: true)
    end
  end
end
