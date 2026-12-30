# One call of a tool: the JSON request a client of the application's API would send for
# the same action, handed to the router, so the auto controller answers it with its own
# scope, policy and permitted attributes.
class Fusion::Mcp::ToolCall
  # Set in the request's environment, where no header a client sends can reach, for
  # Fusion::Mcp::ToolCallable to read.
  MARK = "fusion_mcp.tool_call".freeze

  # Where the application is, as the client's own request found it, for the URLs in a record.
  FORWARDED = %w[ HTTP_HOST SERVER_NAME SERVER_PORT rack.url_scheme HTTPS REMOTE_ADDR HTTP_X_FORWARDED_FOR
    HTTP_X_FORWARDED_HOST HTTP_X_FORWARDED_PORT HTTP_X_FORWARDED_PROTO HTTP_X_FORWARDED_SSL action_dispatch.request_id ].freeze

  Result = Data.define(:body, :error) do
    def error? = error
  end

  def initialize(tool, arguments, request:)
    @tool = tool
    @arguments = arguments.transform_keys(&:to_sym)
    @request = request
  end

  def result
    status, headers, body = Rails.application.routes.call(environment)
    text = +""
    body.each { |part| text << part }
    body.close if body.respond_to?(:close)

    answer(status, headers, text)
  rescue ActiveRecord::RecordNotFound => error
    # A nested tool names the parent when it is the parent that was not found.
    missing = error.model&.safe_constantize || @tool.model
    refused "There is no such #{missing.model_name.human.downcase}, or you may not see it."
  rescue ActionController::BadRequest => error
    refused error.message
  end

  private
    def name = @tool.model.model_name.human.downcase

    def environment
      options = { method: @tool.verb, "HTTP_ACCEPT" => "application/json" }
      options.merge!(input: body.to_json, "CONTENT_TYPE" => "application/json") if body

      Rails.application.env_config
        .merge(Rack::MockRequest.env_for(path, options))
        .merge(@request.env.slice(*FORWARDED))
        .merge(MARK => true)
    end

    def path
      ids = @arguments.slice(:id, @tool.parent_param&.to_sym).transform_values(&:to_s)

      Rails.application.routes.url_for(controller: "/#{@tool.controller.controller_path}", action: @tool.action,
        format: :json, only_path: true, params: query, **ids)
    end

    # The index's own parameters: its search, its page and its enum filters.
    def query
      return {} unless @tool.action == :index

      @arguments.except(:query, @tool.parent_param&.to_sym).merge(q: @arguments[:query]).compact
    end

    def body
      return unless @tool.action.in?(%i[ create update ])

      { @tool.model.model_name.param_key => @arguments.except(:id, @tool.parent_param&.to_sym) }
    end

    def answer(status, headers, text)
      case status
      when 200, 201 then Result.new(body: found(JSON.parse(text), headers), error: false)
      when 204 then Result.new(body: { destroyed: true }, error: false)
      when 403 then refused JSON.parse(text)["error"]
      when 404 then refused "There is no such #{name}, or you may not see it."
      when 422 then Result.new(body: { errors: JSON.parse(text) }, error: true)
      else refused "The application could not do that."
      end
    end

    def found(records, headers)
      return records unless @tool.action == :index

      following = headers["link"] || headers["Link"]
      { records: records, next_page: (@arguments.fetch(:page, 1).to_i + 1 if following) }
    end

    def refused(reason) = Result.new(body: { error: reason }, error: true)
end
