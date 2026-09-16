# frozen_string_literal: true

require "dummy_helper"

# The page the generator installs, as the dummy carries it (the generator test holds
# the two copies equal).
class UserAccessTokensTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
  end

  test "creating a token shows it once, and the token then signs a JSON request in" do
    assert_difference -> { @user.access_tokens.count }, 1 do
      post user_access_tokens_path, params: { user_access_token: { name: "Script", permission: "write" } }
    end
    assert_redirected_to user_access_tokens_path

    follow_redirect!
    assert_response :ok
    token = @user.access_tokens.last.token
    assert_select "#access-token code", text: token

    get user_access_tokens_path
    assert_select "#access-token", count: 0
    assert_select "th", text: "Script"

    reset!
    get people_path, headers: { "Authorization" => "Bearer #{token}" }, as: :json
    assert_response :ok
  end

  test "a token needs a name" do
    assert_no_difference -> { User::AccessToken.count } do
      post user_access_tokens_path, params: { user_access_token: { name: "", permission: "read" } }
    end
    assert_response :unprocessable_entity
  end

  test "a person revokes their own token and cannot reach another's" do
    mine = @user.access_tokens.create!(name: "Mine")
    theirs = sign_up("other@example.com").access_tokens.create!(name: "Theirs")

    assert_difference -> { User::AccessToken.count }, -1 do
      delete user_access_token_path(mine)
    end
    assert_redirected_to user_access_tokens_path

    delete user_access_token_path(theirs)
    assert_response :not_found
    assert User::AccessToken.exists?(theirs.id)
  end

  test "the new page renders" do
    get new_user_access_token_path
    assert_response :ok
    assert_select "form[action=?]", user_access_tokens_path
  end
end
