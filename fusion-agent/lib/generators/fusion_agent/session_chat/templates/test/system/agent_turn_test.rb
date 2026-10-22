require_relative "application_system_test_case"

# One turn through the whole machine in a real browser: composer → job → reply →
# the first-reply check → broadcast → pane. The model's reply is scripted, so the
# test needs no key and no recording. If this fails, a part of the machine is
# missing — tables, cable, job adapter, JS — not the domain.
class AgentTurnTest < ApplicationSystemTestCase
  test "one turn crosses the whole machine" do
    script_agent_responses(agent_reply("CANARY")) do
      sign_in_as users(:one)
      visit session_path

      submit_agent_message "Reply with the single word CANARY."
      assert_agent_response_contains "CANARY"
    end
  end
end
