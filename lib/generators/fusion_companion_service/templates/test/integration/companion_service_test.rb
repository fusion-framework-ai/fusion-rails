require "test_helper"

# A companion service signs a user in through this application: the browser goes to the
# service with a code, and the service's server exchanges the code for a token. The test
# registers a service of its own, so it does not depend on the ones this application has.
class CompanionServiceTest < ActionDispatch::IntegrationTest
  setup do
    @companion_services = Rails.configuration.fusion_user.companion_services
    Rails.configuration.fusion_user.companion_services = {
      reports: { return_to: "https://reports.example.com/session", secret: "reports-secret" }
    }
  end

  teardown { Rails.configuration.fusion_user.companion_services = @companion_services }

  test "a user opens the service, which reads as them until they sign out" do
    # The user opens the service, which sends the browser here, and they are signed in.
    sign_in_as users(:one)
    get companion_service_sign_in_path("reports", code_challenge: Session::AccessToken.challenge_for("from-the-cookie"))

    # The browser returns to the service with a code.
    returned_to = URI(response.location)
    assert_equal "reports.example.com", returned_to.host
    code = Rack::Utils.parse_query(returned_to.query)["code"]

    # The service's server exchanges the code for a token, once, with the verifier it kept
    # in the browser's cookie.
    exchange code, code_verifier: "another-browsers-cookie"
    assert_response :unauthorized
    exchange code, code_verifier: "from-the-cookie"
    assert_response :success
    token = response.parsed_body["token"]
    assert_equal users(:one).id, response.parsed_body.dig("user", "id")
    assert_equal users(:one), Session::AccessToken.find_by_token(token).user
    exchange code, code_verifier: "from-the-cookie"
    assert_response :unauthorized

    # The user signs out, and the token ends.
    delete session_path
    assert_nil Session::AccessToken.find_by_token(token)
    patch companion_service_access_token_path("reports"), params: { token: token }, headers: from_the_service, as: :json
    assert_response :unauthorized
  end

  test "a deactivated user's token ends" do
    access_token = users(:one).sessions.create!.access_tokens.issue("reports", token: "in-use", expires_at: 1.hour.from_now)
    assert_equal access_token, Session::AccessToken.find_by_token("in-use")

    users(:one).deactivate
    assert_nil Session::AccessToken.find_by_token("in-use")
  end

  private
    def exchange(code, code_verifier:)
      post companion_service_access_token_path("reports"), params: { code: code, code_verifier: code_verifier }, headers: from_the_service, as: :json
    end

    def from_the_service = { "Authorization" => "Bearer reports-secret" }
end
