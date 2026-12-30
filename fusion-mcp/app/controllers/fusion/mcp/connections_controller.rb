# The page where a signed-in user lets an MCP client use the application's tools as them.
# The application's own controller, so its sign-in guards the page.
class Fusion::Mcp::ConnectionsController < ApplicationController
  layout "auth"
  # Any signed-in user may connect a client, and each tool asks the model's policy.
  skip_after_action :verify_fusion_authorization, raise: false
  # An access token signs a JSON request in. Answered here, a token could issue another.
  before_action { head :not_acceptable if request.format.symbol.in?(%i[ json jsonapi ]) }
  before_action :set_client
  before_action :require_a_request_this_server_answers
  helper_method :asks_to_write?

  def new
  end

  def create
    code = Fusion::Mcp::SignInCode.issue(user: Current.user, client: @client, redirect_uri: params[:redirect_uri],
      code_challenge: params[:code_challenge], write: asks_to_write?)
    send_back code: code
  end

  def destroy
    send_back error: "access_denied"
  end

  private
    # Checked before anything is sent anywhere: until it is, the return address is a stranger's word.
    def set_client
      @client = Fusion::Mcp::Client.find(params[:client_id].to_s)
      refuse "#{@client.name} may not be sent back to #{params[:redirect_uri]}." unless @client.returns_to?(params[:redirect_uri].to_s)
    rescue Fusion::Mcp::Client::Unknown => error
      refuse error.message
    end

    def require_a_request_this_server_answers
      if params[:response_type] != "code" || params[:code_challenge].blank? || params[:code_challenge_method] != "S256"
        send_back error: "invalid_request"
      elsif Array.wrap(params[:resource]) != [ fusion_mcp_url ]
        send_back error: "invalid_target"
      end
    end

    def asks_to_write?
      params[:scope].to_s.split.include?("write") && Fusion::Mcp::ToolSet.writes?
    end

    def send_back(**answer)
      uri = URI.parse(params[:redirect_uri])
      uri.query = URI.encode_www_form(URI.decode_www_form(uri.query.to_s) + answer.merge(state: params[:state]).compact.to_a)
      redirect_to uri.to_s, allow_other_host: true
    end

    def refuse(reason)
      @reason = reason
      render :error, status: :bad_request
    end
end
