# frozen_string_literal: true

require "dummy_helper"

# A companion service signs a user in through the application, as the browser and the
# service's own server see it. The dummy carries what the generator installs (the generator
# test holds the two copies equal), and registers its services in
# config/initializers/fusion_user.rb.
class CompanionServicesTest < ActionDispatch::IntegrationTest
  # The example of RFC 7636, Appendix B.
  VERIFIER = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
  CHALLENGE = "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"

  setup { @user = sign_up }

  test "a signed-in user goes to the service with a code, which its server exchanges for a token" do
    sign_in

    get companion_service_sign_in_path("reports", code_challenge: CHALLENGE, state: "from-the-cookie")
    assert_response :redirect
    returned_to = URI(response.location)
    assert_equal "https://reports.example.com/session", returned_to.to_s.split("?").first
    assert_equal %w[ code state ], Rack::Utils.parse_query(returned_to.query).keys
    assert_equal "from-the-cookie", Rack::Utils.parse_query(returned_to.query)["state"]

    freeze_time do
      exchange returned_code
      assert_response :ok
      assert_equal 1.hour.from_now, Time.zone.parse(answer["expires_at"])
    end
    assert_equal @user, Session::AccessToken.find_by_token(answer["token"]).user
    assert_equal({ "id" => @user.id, "name" => nil, "roles" => %w[ member readonly ] }, answer["user"])
    assert_not_includes response.body, @user.email_address
  end

  test "the service is given the name of a user who has one" do
    @user.update!(first_name: "Jane", last_name: "Doe")
    sign_in

    exchange code_for("reports")
    assert_equal "Jane Doe", answer.dig("user", "name")
  end

  test "a user who is signed out signs in first, then goes to the service" do
    get companion_service_sign_in_path("reports", code_challenge: CHALLENGE)
    assert_redirected_to new_session_path

    sign_in
    assert_redirected_to companion_service_sign_in_url("reports", code_challenge: CHALLENGE)
    follow_redirect!
    assert_match %r{\Ahttps://reports\.example\.com/session\?code=\w+\z}, response.location
  end

  test "a request Turbo makes is told to load the page in the browser, and makes no code" do
    sign_in

    assert_no_difference -> { Session::AccessToken.count } do
      get companion_service_sign_in_path("reports", code_challenge: CHALLENGE), headers: { "X-Turbo-Request-Id" => "1" }
    end
    assert_response :ok
    assert_select "meta[name=turbo-visit-control][content=reload]"
  end

  test "an address registered with a parameter of its own keeps it" do
    sign_in

    get companion_service_sign_in_path("forecasts", code_challenge: CHALLENGE)
    assert_match %r{\Ahttps://forecasts\.example\.com/session\?from=app&code=\w+\z}, response.location
  end

  test "a service that is not registered, or has no secret, has no sign-in page" do
    sign_in

    get companion_service_sign_in_path("elsewhere", code_challenge: CHALLENGE, return_to: "https://elsewhere.example.com")
    assert_response :not_found
    get companion_service_sign_in_path("notebooks", code_challenge: CHALLENGE)
    assert_response :not_found
  end

  test "a sign-in without a challenge is refused" do
    sign_in

    get companion_service_sign_in_path("reports", state: "abc")
    assert_response :bad_request
  end

  test "a code works only for the browser that began the sign-in" do
    sign_in
    stolen = code_for("reports")

    # The thief's own sign-in gave their browser a verifier of its own.
    exchange stolen, code_verifier: "the-thiefs-own-verifier"
    assert_refused
    exchange stolen, code_verifier: nil
    assert_refused
    exchange stolen, code_verifier: CHALLENGE
    assert_refused

    exchange stolen
    assert_response :ok
  end

  test "a user's own access token opens no sign-in" do
    get companion_service_sign_in_path("reports", code_challenge: CHALLENGE, format: :json), headers: bearer(@user, permission: :write)
    assert_response :not_acceptable
  end

  test "a code works once" do
    sign_in
    code = code_for("reports")

    exchange code
    assert_response :ok
    exchange code
    assert_refused
  end

  test "a code works for a minute" do
    sign_in
    code = code_for("reports")

    travel 61.seconds
    exchange code
    assert_refused
  end

  test "a code works for the service it was made for, with that service's secret" do
    sign_in
    code = code_for("reports")

    exchange code, service: "forecasts", secret: "forecasts-secret"
    assert_refused
    exchange code, secret: "forecasts-secret"
    assert_refused
    exchange code, secret: nil
    assert_refused
    exchange code, service: "notebooks", secret: ""
    assert_refused

    exchange code
    assert_response :ok, "a refused request leaves the code as it was"
  end

  test "a made-up code, a missing one and a list of them are refused alike" do
    [ "nonsense", nil, "", [ "a" ], { "a" => "b" } ].each do |code|
      exchange code
      assert_refused
    end
  end

  test "a token is exchanged for a new one, and works until its own hour ends" do
    sign_in
    exchange code_for("reports")
    first = answer["token"]

    travel 50.minutes
    renew first
    assert_response :ok
    second = answer["token"]
    assert_not_equal first, second
    assert_equal @user.id, answer.dig("user", "id")
    assert Session::AccessToken.find_by_token(first)

    travel 11.minutes
    assert_nil Session::AccessToken.find_by_token(first)
    assert Session::AccessToken.find_by_token(second)
    renew first
    assert_refused
  end

  test "a new role is in the next token's answer" do
    sign_in
    exchange code_for("reports")
    @user.role_admin!

    renew answer["token"]
    assert_equal %w[ admin member readonly ], answer.dig("user", "roles")
  end

  test "one service cannot renew another's token" do
    sign_in
    exchange code_for("reports")

    renew answer["token"], service: "forecasts", secret: "forecasts-secret"
    assert_refused
  end

  test "signing out ends the token and the code" do
    sign_in
    exchange code_for("reports")
    token = answer["token"]
    code = code_for("reports")

    delete session_path
    assert_nil Session::AccessToken.find_by_token(token)
    renew token
    assert_refused
    exchange code
    assert_refused
  end

  test "signing out in another browser leaves the token as it was" do
    sign_in
    exchange code_for("reports")
    @user.sessions.create!.destroy

    assert Session::AccessToken.find_by_token(answer["token"])
  end

  test "a token ends when nobody has used the session for two weeks, and does not count as use" do
    sign_in
    session = @user.sessions.sole
    exchange code_for("reports")

    travel Session::INACTIVITY_LIMIT - 30.minutes
    token = session.access_tokens.issue("reports", token: "still-active", expires_at: 1.hour.from_now).token
    renew token
    assert_response :ok

    travel 31.minutes
    renew token
    assert_refused
    assert_nil Session::AccessToken.find_by_token(token)
  end

  test "the token opens no page of the application" do
    sign_in
    exchange code_for("reports")
    headers = { "Authorization" => "Bearer #{answer["token"]}" }
    reset!

    get people_path, headers: headers, as: :json
    assert_response :unauthorized
    get people_path, headers: headers
    assert_redirected_to new_session_path
  end

  test "no code, token or secret is stored as it is" do
    sign_in
    code = code_for("reports")
    stored = -> { Session::AccessToken.all.map(&:attributes).to_s }
    assert_not_includes stored.call, code

    exchange code
    assert_not_includes stored.call, answer["token"]
    assert_not_includes CompanionService.find_by_name("reports").inspect, "reports-secret"
  end

  test "no code, verifier, token or secret reaches the log" do
    log = StringIO.new
    loggers = [ ActionController::Base, ActionController::API ].index_with(&:logger)
    loggers.each_key { |controller| controller.logger = ActiveSupport::Logger.new(log) }
    sign_in
    code = code_for("reports")
    exchange code
    token = answer["token"]
    renew token

    assert_includes log.string, "Redirected to https://reports.example.com/session?code=[FILTERED]"
    [ code, VERIFIER, token, answer["token"], "reports-secret" ].each { |secret| assert_not_includes log.string, secret }
  ensure
    loggers.each { |controller, logger| controller.logger = logger }
  end

  test "a session keeps no row for a token that has ended" do
    sign_in
    code_for("reports")
    travel 2.minutes

    assert_no_difference -> { Session::AccessToken.count } do
      code_for("reports")
    end
  end

  test "clearing sessions without callbacks clears their tokens" do
    sign_in
    code_for("reports")

    Session.delete_all
    assert_equal 0, Session::AccessToken.count
  end

  test "with forgery protection on, the service's server still exchanges a code" do
    sign_in
    code = code_for("reports")
    ActionController::Base.allow_forgery_protection = true

    # The service's server has no cookie of the application's.
    reset!
    exchange code
    assert_response :ok
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  private
    def sign_in
      post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    end

    def code_for(service)
      get companion_service_sign_in_path(service, code_challenge: CHALLENGE)
      returned_code
    end

    def returned_code = Rack::Utils.parse_query(URI(response.location).query).fetch("code")

    def exchange(code, service: "reports", secret: "reports-secret", code_verifier: VERIFIER)
      post companion_service_access_token_path(service), params: { code: code, code_verifier: code_verifier }, headers: sent_by(secret), as: :json
    end

    def renew(token, service: "reports", secret: "reports-secret")
      patch companion_service_access_token_path(service), params: { token: token }, headers: sent_by(secret), as: :json
    end

    def sent_by(secret) = secret ? { "Authorization" => "Bearer #{secret}" } : {}

    def answer = response.parsed_body

    # The same words whatever was wrong.
    def assert_refused
      assert_response :unauthorized
      assert_equal "HTTP Token: Access denied.\n", response.body
    end
end
