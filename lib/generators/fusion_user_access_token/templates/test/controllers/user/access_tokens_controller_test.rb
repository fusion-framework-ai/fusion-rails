require "test_helper"

class User::AccessTokensControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:one) }

  test "creating a token shows it once" do
    assert_difference -> { users(:one).access_tokens.count }, 1 do
      post user_access_tokens_path, params: { user_access_token: { name: "Script", permission: "write" } }
    end
    assert_redirected_to user_access_tokens_path

    follow_redirect!
    assert_select "#access-token code", text: users(:one).access_tokens.find_by!(name: "Script").token

    get user_access_tokens_path
    assert_select "#access-token", count: 0
  end

  test "a token needs a name" do
    assert_no_difference -> { User::AccessToken.count } do
      post user_access_tokens_path, params: { user_access_token: { name: "", permission: "read" } }
    end
    assert_response :unprocessable_entity
  end

  test "a person revokes their own token and cannot reach another's" do
    assert_difference -> { User::AccessToken.count }, -1 do
      delete user_access_token_path(user_access_tokens(:reading))
    end
    assert_redirected_to user_access_tokens_path

    # Another person's token is not found — a 404, as the test environment renders one.
    assert_no_difference -> { User::AccessToken.count } do
      delete user_access_token_path(user_access_tokens(:someone_elses))
    end
    assert_response :not_found
  end

  test "the page lists only the signed-in person's tokens" do
    get user_access_tokens_path
    assert_response :success
    assert_select "th", text: user_access_tokens(:reading).name
    assert_select "th", text: user_access_tokens(:someone_elses).name, count: 0
  end
end
