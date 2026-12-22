require "test_helper"

# A companion service reads a dataset as the user who opened it, and an admin sees that it
# did. The dataset is the test's own, so it does not depend on the ones this application has.
class DatasetReadsTest < ActionDispatch::IntegrationTest
  class ColleaguesDataset < ApplicationDataset
    records User
    columns :id, :role

    def self.dataset_name = "colleagues"
  end

  test "a service reads the records its user may see, and the read is on record" do
    # The service has a token from the user's session.
    session = users(:one).sessions.create!
    token = session.access_tokens.issue("reports", token: "in-use", expires_at: 1.hour.from_now).token

    # It reads one record on each line, then their number.
    read_as token
    assert_response :success
    lines = response.body.each_line.map { JSON.parse(it) }
    assert_equal User.active.pluck(:id).sort, lines[..-2].map { it["id"] }.sort
    assert_equal({ "records_count" => User.active.count }, lines.last)

    # An admin sees who read what, and for which report.
    sign_in_as users(:admin)
    get dataset_reads_path
    assert_response_success with_title: "Dataset reads"
    assert_table_row "colleagues", with: [ "headcount", User.active.count ]

    # The user signs out, and the service reads no more.
    session.destroy
    read_as token
    assert_response :unauthorized
  end

  test "a member may not see who read what" do
    sign_in_as users(:one)

    get dataset_reads_path
    assert_response :forbidden
  end

  private
    def read_as(token)
      get dataset_path("colleagues", format: :ndjson), params: { report: "headcount" }, headers: { "Authorization" => "Bearer #{token}" }
    end
end
