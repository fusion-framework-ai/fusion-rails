require_relative "application_system_test_case"

# One recorded turn through the whole machine in a real browser: composer → job →
# completion → the first-reply check → broadcast → pane. The cassette ships with
# fusion-agent; VCR matches requests on method + URI, so it replays here whatever
# this app's prompts say, and the reply is fixed. If this fails, a part of the
# machine is missing — tables, cable, job adapter, JS — not the domain.
class AgentTurnTest < ApplicationSystemTestCase
  test "one recorded turn crosses the whole machine" do
    VCR.use_cassette("fusion_agent/canary") do
      sign_in_as users(:one)
      visit session_path

      submit_agent_message "Reply with the single word CANARY."
      assert_agent_response_contains "CANARY"
    end
  end
end
