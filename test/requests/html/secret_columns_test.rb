# frozen_string_literal: true

require "dummy_helper"

# With no permit:, an auto controller leaves out the columns Rails keeps out of its
# logs: a password digest, a token, a key. It neither shows, accepts nor searches
# them. Email is the exception.
class HtmlSecretColumnsTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }
    @client = ApiClient.create!(name: "Billing", email_address: "billing@example.com",
      password_digest: "$2a$12$digest", token: "tok_live_abc", api_key: "key_live_xyz")
  end

  test "the show page and the index leave them out, and keep the email address" do
    get api_client_path(@client)
    assert_includes response.body, "billing@example.com"
    %w[ $2a$12$digest tok_live_abc key_live_xyz ].each { |secret| assert_not_includes response.body, secret }

    get api_clients_path
    %w[ $2a$12$digest tok_live_abc key_live_xyz ].each { |secret| assert_not_includes response.body, secret }
  end

  test "the form offers no field for them, and ignores them when sent" do
    get new_api_client_path
    assert_select "[name='api_client[email_address]']"
    %w[ password_digest token api_key ].each { |column| assert_select "[name='api_client[#{column}]']", 0 }

    post api_clients_path, params: { api_client: { name: "Shipping", token: "tok_planted", api_key: "key_planted" } }
    shipping = ApiClient.find_by!(name: "Shipping")
    assert_nil shipping.token
    assert_nil shipping.api_key
  end

  test "search does not match them" do
    get api_clients_path, params: { q: "tok_live" }
    assert_not_includes response.body, "Billing"
  end

  test "JSON leaves them out" do
    get api_client_path(@client, format: :json)
    body = response.parsed_body
    assert_equal "billing@example.com", body["email_address"]
    %w[ password_digest token api_key ].each { |column| assert_not body.key?(column), column }
  end

  # google_sign_in filters Google's code parameter as :code.
  test "a column with code in its name is not secret, and the code parameter still is" do
    get new_organization_path
    assert_select "[name='organization[postal_code]']"

    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    assert_equal({ "code" => "[FILTERED]", "postal_code" => "62704" }, filter.filter("code" => "4/0Abc", "postal_code" => "62704"))
  end
end
