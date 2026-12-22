# Where a companion service sends a browser to sign in. The application's own sign-in guards
# it, and a signed-in user goes straight back to the service with a code.
class CompanionServices::SignInsController < ApplicationController
  skip_after_action :verify_fusion_authorization, raise: false
  # The page is HTML. An access token, which signs a JSON request in, has no session to share.
  before_action { head :not_acceptable if request.format.symbol.in?(%i[ json jsonapi ]) }
  before_action :reload_without_turbo, if: -> { request.headers["X-Turbo-Request-Id"].present? }

  def show
    companion_service = CompanionService.find_by_name(params[:companion_service_name]) || raise(ActiveRecord::RecordNotFound)
    access_token = Current.session.access_tokens.issue_code(companion_service, code_challenge: params.expect(:code_challenge))

    redirect_to companion_service.return_address(code: access_token.code, **state), allow_other_host: true
  end

  private
    # The service's own note of where it was, handed back as it came.
    def state = params.permit(:state).to_h.symbolize_keys

    # Turbo submits the sign-in form with fetch, which can't follow a redirect to another
    # hostname. This tells it to have the browser open the page itself.
    def reload_without_turbo
      render html: helpers.tag.meta(name: "turbo-visit-control", content: "reload")
    end
end
