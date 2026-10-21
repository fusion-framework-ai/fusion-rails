require "test_helper"
require "turbo/broadcastable/test_helper"

# One request can save an engagement several times; the page is redrawn from a job,
# not once in the request for each save.
class Fusion::Agent::Engagement::ConversationRenderingTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include Turbo::Broadcastable::TestHelper

  setup do
    @user = users(:barret)
    @conversation = @user.start_conversation!
  end

  test "a change to the conversation is broadcast from a job, not during the save" do
    assert_no_turbo_stream_broadcasts(@user) do
      assert_enqueued_jobs 1, only: Turbo::Streams::ActionBroadcastJob do
        @conversation.update!(title: "Renamed")
      end
    end
  end
end
