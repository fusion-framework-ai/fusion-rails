require "test_helper"

class User::AccessTokenTest < ActiveSupport::TestCase
  test "a read token reads and nothing else" do
    token = user_access_tokens(:reading)

    assert token.allows?("GET")
    assert token.allows?("HEAD")
    assert_not token.allows?("POST")
    assert_not token.allows?("PATCH")
    assert_not token.allows?("DELETE")
  end

  test "a write token does everything" do
    token = user_access_tokens(:writing)

    %w[ GET HEAD POST PATCH PUT DELETE ].each { |method| assert token.allows?(method), method }
  end

  test "a new token gets a secret of its own and reads by default" do
    token = users(:one).access_tokens.create!(name: "Script")

    assert token.token.present?
    assert token.permission_read?
  end
end
