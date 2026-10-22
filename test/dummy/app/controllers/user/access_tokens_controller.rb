# The tokens a person issues to API clients. Hand-rolled rather than an auto
# controller: the raw token is shown once, at creation, and the form must not offer
# a user to issue for. Scoping every query to Current.user is the authorization.
class User::AccessTokensController < ApplicationController
  layout -> { request.headers["Turbo-Frame"].present? ? false : "auto" }
  skip_after_action :verify_fusion_authorization, raise: false
  # The page is HTML. A token issues nothing, not even another token.
  before_action { head :not_acceptable if request.format.symbol.in?(%i[ json jsonapi ]) }

  def index
    @access_tokens = Current.user.access_tokens.order(created_at: :desc)
  end

  def new
    @access_token = Current.user.access_tokens.new
  end

  # The token travels once, in the flash, to the page that shows it. It is kept
  # nowhere a page can read again.
  def create
    @access_token = Current.user.access_tokens.new(access_token_params)

    if @access_token.save
      redirect_to user_access_tokens_path, flash: { access_token: @access_token.token }
    else
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    Current.user.access_tokens.find(params[:id]).destroy!
    redirect_to user_access_tokens_path, notice: "Token revoked.", status: :see_other
  end

  private
    # The auto partials — breadcrumbs, notice, errors, the components — resolve
    # from here as they do for an auto-controller.
    def _prefixes
      super | [ "auto" ]
    end

    def access_token_params
      params.expect(user_access_token: [ :name, :permission ])
    end
end
