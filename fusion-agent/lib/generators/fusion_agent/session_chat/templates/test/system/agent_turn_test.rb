require_relative "application_system_test_case"

# One recorded turn through the whole machine in a real browser: composer → job →
# completion → the attachments check → broadcast → pane. The cassette ships with
# fusion-agent, recorded in its own harness; VCR matches requests on method + URI,
# so it replays here whatever this app's prompts say, and the reply is fixed. If
# this fails, a part of the machine is missing — tables, cable, job adapter, JS —
# not the domain.
class AgentTurnTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  test "one recorded turn crosses the whole machine" do
    VCR.use_cassette("fusion_agent/canary") do
      sign_in_as users(:one)
      visit session_path

      # The reply crossed job → broadcast → pane without a page load. Asserted
      # inside the block on purpose: it holds the block open until the job has
      # run, so the job is enqueued — and performed inline — before the block
      # ends. Waiting on the sent message is not enough: it is broadcast before
      # the request enqueues the job, and a fast render closes the block with
      # the job merely queued.
      perform_enqueued_jobs do
        fill_in "content", with: "Say the canary word."
        click_on "Send"
        assert_text "CANARY", wait: 5
      end
    end
  end
end
