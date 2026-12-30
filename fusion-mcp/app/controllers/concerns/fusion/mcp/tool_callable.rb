# What lets an auto controller answer a tool call from Fusion::Mcp::ToolCall as it
# answers a JSON request. Fusion::Mcp::ServersController has already found the user and
# checked what their token may do, and the application's own sign-in reads a session or
# an access token, neither of which the tool call carries.
module Fusion::Mcp::ToolCallable
  private
    def mcp_tool_call?
      request.env[Fusion::Mcp::ToolCall::MARK] == true
    end

    def require_authentication
      super unless mcp_tool_call?
    end

    # A tool call rode no session, so there is none to borrow.
    def verified_request?
      mcp_tool_call? || super
    end

    def serves_json?
      super || (mcp_tool_call? && request.format.json? && action_name.to_sym.in?(self.class.mcp_actions))
    end
end
