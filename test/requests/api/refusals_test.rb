# frozen_string_literal: true

require "dummy_helper"

class ApiRefusalsTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    @organization = Organization.create!(name: "Apple Corps")
  end

  test "no token is 401" do
    get people_path, as: :json
    assert_response :unauthorized
    assert_match(/\ABearer resource_metadata=/, response.headers["WWW-Authenticate"])
  end

  test "an unknown token is 401" do
    get people_path, headers: { "Authorization" => "Bearer nonsense" }, as: :json
    assert_response :unauthorized
  end

  test "a read token reads" do
    get people_path, headers: bearer(@user), as: :json
    assert_response :ok
  end

  test "a read token cannot write, whatever the verb is dressed as" do
    post people_path, params: { first_name: "x", last_name: "y", organization_id: @organization.id }, headers: bearer(@user), as: :json
    assert_response :unauthorized
    assert_equal 0, Person.count

    person = @organization.people.create!(first_name: "Ringo", last_name: "Starr")
    post person_path(person, format: :json), params: { _method: "delete" }, headers: bearer(@user)
    assert_response :unauthorized
    assert Person.exists?(person.id)
  end

  test "a member's token is refused where the policy says admin" do
    get products_path, headers: bearer(@user), as: :json
    assert_response :forbidden
    assert response.parsed_body["error"].present?
  end

  test "a resource without an api refuses json" do
    get tags_path, headers: bearer(@user), as: :json
    assert_response :not_acceptable
  end

  test "new and edit have no json" do
    get new_person_path, headers: bearer(@user), as: :json
    assert_response :not_acceptable
  end

  test "the token page has no json, so a token cannot issue a token" do
    get user_access_tokens_path, headers: bearer(@user), as: :json
    assert_response :not_acceptable

    writer = bearer(@user, permission: :write)
    assert_no_difference -> { User::AccessToken.count } do
      post user_access_tokens_path, params: { user_access_token: { name: "Minted", permission: "write" } }, headers: writer, as: :json
    end
    assert_response :not_acceptable
  end

  test "an unknown record is 404" do
    get person_path(0), headers: bearer(@user), as: :json
    assert_response :not_found
  end

  test "a body that is not JSON is 400" do
    post people_path(format: :json), params: "{not json", headers: bearer(@user, permission: :write).merge("Content-Type" => "application/json")
    assert_response :bad_request
  end

  test "html without a session still redirects to sign in" do
    get people_path
    assert_redirected_to new_session_path
  end

  test "a bearer header does nothing for html" do
    get people_path, headers: bearer(@user)
    assert_redirected_to new_session_path
  end

  test "a JSON request with an Authorization header is the token's, not the cookie's, on every verb" do
    admin = sign_up("admin@example.com", role: :admin)
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }

    get products_path, headers: bearer(admin), as: :json
    assert_response :ok, "the admin's token decides a GET"

    post products_path, params: { name: "Drum kit", organization_id: @organization.id }, headers: bearer(admin, permission: :write), as: :json
    assert_response :created, "the admin's token decides a POST"

    get products_path, headers: { "Authorization" => "Bearer nonsense" }, as: :json
    assert_response :unauthorized, "a bad token is not rescued by the cookie"

    get products_path, as: :json
    assert_response :forbidden, "without the header the cookie's member is the user"
  end

  test "with forgery protection on, a bearer posts and a cookie session without its token does not" do
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    assert_response :redirect
    ActionController::Base.allow_forgery_protection = true

    post people_path, params: { first_name: "x", last_name: "y", organization_id: @organization.id }, as: :json
    assert_response :unprocessable_entity
    assert_equal "Unprocessable Content", response.parsed_body["error"]
    assert_equal 0, Person.count

    reset!
    post people_path, params: { first_name: "x", last_name: "y", organization_id: @organization.id }, headers: bearer(@user, permission: :write), as: :json
    assert_response :created
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  test "with forgery protection on, a JSON request with no session has nothing to forge" do
    ActionController::Base.allow_forgery_protection = true

    post people_path, params: { first_name: "x", last_name: "y", organization_id: @organization.id }, as: :json
    assert_response :unauthorized, "no credential at all is 401, as documented, not the forgery answer"
    assert_equal 0, Person.count

    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }, as: :json
    assert_response :redirect, "a sign-in over JSON works: there was no session to forge"
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  test "a page that is not a number is the first page, and a scalar under the param key is 400" do
    get people_path("page[]" => "1"), headers: bearer(@user), as: :json
    assert_response :ok

    post people_path, params: { person: "junk", first_name: "x" }, headers: bearer(@user, permission: :write), as: :json
    assert_response :bad_request
  end
end
