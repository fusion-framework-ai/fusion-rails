# The parameters, and the answer sent back, are those of OAuth's authorization request (RFC 6749 section 4.1, with PKCE).
class User::OauthsController < ApplicationController
  layout "auth"
  skip_after_action :verify_fusion_authorization, raise: false
  # A token can sign a JSON request in, and a token must not issue another.
  before_action { head :not_acceptable if request.format.symbol.in?(%i[ json jsonapi ]) }
  before_action :set_oauth

  def new
  end

  def create
    @oauth.save!
    send_back code: @oauth.code
  end

  def destroy
    send_back error: "access_denied"
  end

  private
    # The client and its return address are checked before the browser is sent anywhere:
    # until they are, the return address is a stranger's word.
    def set_oauth
      @oauth = Current.user.oauths.new(params.permit(:client_id, :redirect_uri, :code_challenge))
      @oauth.permission = :write if params[:scope].to_s.split.include?("write")
      @oauth.validate

      if @oauth.errors.include?(:client_id) || @oauth.errors.include?(:redirect_uri)
        render :error, status: :bad_request
      elsif @oauth.errors.any? || params[:response_type] != "code" || params[:code_challenge_method] != "S256"
        send_back error: "invalid_request"
      elsif params[:resource].present? && !params[:resource].to_s.start_with?(request.base_url)
        send_back error: "invalid_target"
      end
    end

    def send_back(**answer)
      uri = URI.parse(@oauth.redirect_uri)
      uri.query = URI.encode_www_form(URI.decode_www_form(uri.query.to_s) + answer.merge(state: params[:state]).compact.to_a)
      redirect_to uri.to_s, allow_other_host: true
    end
end
