class User::OauthsController < ApplicationController
  layout "auth"
  skip_after_action :verify_fusion_authorization, raise: false
  # An access token signs a JSON request in. A client that holds one must not issue itself another,
  # which would go on working after the user deletes the first.
  before_action { head :not_acceptable if request.format.symbol.in?(%i[ json jsonapi ]) }
  before_action :set_oauth

  rescue_from User::Oauth::ClientMetadata::NotFound do
    @oauth.errors.add(:client_id, "is not a client this application can read")
    render :error, status: :bad_request
  end

  def new
  end

  def create
    @oauth.save!
    redirect_to_client code: @oauth.code
  end

  def destroy
    redirect_to_client error: "access_denied"
  end

  private
    def set_oauth
      @oauth = Current.user.oauths.new(params.permit(:client_id, :redirect_uri, :code_challenge, :code_challenge_method, :response_type))

      unless @oauth.valid?
        if @oauth.redirect_uri_verified?
          redirect_to_client error: "invalid_request"
        else
          render :error, status: :bad_request
        end
      end
    end

    def redirect_to_client(**oauth_response)
      redirect_to @oauth.redirect_uri_with(**oauth_response, state: params[:state], iss: request.base_url), allow_other_host: true
    end
end
