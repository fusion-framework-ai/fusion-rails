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

      perform_enqueued_jobs do
        fill_in "content", with: "Say the canary word."
        click_on "Send"
        assert_text "Say the canary word.", wait: 5
      end

      # The reply crossed job → broadcast → pane without a page load.
      assert_text "CANARY", wait: 5
    end
  end
end
