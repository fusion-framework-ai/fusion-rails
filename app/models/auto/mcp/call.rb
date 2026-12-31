module Auto
  module Mcp
    class Call
      def initialize(action, arguments, client_request)
        @action, @arguments, @client_request = action, arguments, client_request
      end

      def result
        if resource.nil?
          error "#{@action.name} takes one of these resources: #{@action.resources.map(&:name).to_sentence}."
        elsif missing_id_arguments.any?
          error "#{@action.name} of #{resource.name} needs #{missing_id_arguments.to_sentence}."
        else
          case response.status
          when 200, 201 then content(@action.name == :index ? { records: response_json, next_page: next_page } : response_json)
          when 204 then content({ destroyed: true })
          when 403 then error response_json["error"]
          when 404 then error "There is no such record, or you may not see it."
          when 422 then content({ errors: response_json }, is_error: true)
          else error "The application could not do that."
          end
        end
      end

      private
        def resource = @action.resources.find { |resource| resource.name == @arguments["resource"] }

        def missing_id_arguments
          required_id_arguments = [ ("id" if @action.takes?(:id)), ("parent_id" if resource.nested?) ].compact
          required_id_arguments.reject { |argument| @arguments[argument].present? }
        end

        def response
          @response ||= Rack::MockRequest.new(Rails.application).request(@action.verb, url, request_headers.merge(request_body))
        end

        def url
          path = resource.path_to(@action, id: @arguments["id"], parent_id: @arguments["parent_id"], q: @arguments["query"], page: @arguments["page"])
          "#{@client_request.base_url}#{path}"
        end

        def request_headers
          { "HTTP_ACCEPT" => "application/json", "HTTP_AUTHORIZATION" => @client_request.authorization, "HTTP_HOST" => @client_request.host_with_port,
            "REMOTE_ADDR" => @client_request.remote_ip, "action_dispatch.request_id" => @client_request.request_id }
        end

        def request_body
          @action.takes?(:attributes) ? { input: (@arguments["attributes"] || {}).to_json, "CONTENT_TYPE" => "application/json" } : {}
        end

        def response_json = JSON.parse(response.body)
        def next_page = ((Integer(@arguments["page"], exception: false) || 1) + 1 if response.headers["link"])

        def content(payload, is_error: false) = { content: [ { type: "text", text: payload.to_json } ], isError: is_error }
        def error(message) = content({ error: message }, is_error: true)
    end
  end
end
