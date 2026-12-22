require "test_helper"

# Only PostgreSQL has the limit, so the request suite, which runs on SQLite, can't show it.
class DatasetTimeLimitTest < ActionDispatch::IntegrationTest
  class SlowDataset < ApplicationDataset
    records User, -> { where("pg_sleep(5) IS NOT NULL") }
    columns :id

    def self.dataset_name = "slow"
  end

  setup { skip "This database has no time limit for a query" unless ActiveRecord::Base.connection.adapter_name == "PostgreSQL" }

  test "a query that runs too long is canceled, and the limit ends with the read" do
    token = users(:one).sessions.create!.access_tokens.issue("reports", token: "in-use", expires_at: 1.hour.from_now).token

    stub_const(FusionRails::Dataset, :QUERY_TIME_LIMIT, "100ms") do
      assert_raises(ActiveRecord::QueryCanceled) do
        get dataset_path("slow", format: :ndjson), headers: { "Authorization" => "Bearer #{token}" }
      end
    end

    assert_nil DatasetRead.sole.records_count
    assert_equal "0", ActiveRecord::Base.connection.select_value("SHOW statement_timeout")
  end
end
