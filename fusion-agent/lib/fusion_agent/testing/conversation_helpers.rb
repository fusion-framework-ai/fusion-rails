# frozen_string_literal: true

require "active_job/test_helper"

module FusionAgent
  module Testing
    module ConversationHelpers
      include ActiveJob::TestHelper

      # Sends the message from the composer and returns once the agent has replied.
      #
      # The request enqueues the turn's job after it has broadcast the sent message,
      # so the page cannot say when the job exists. Holding perform_enqueued_jobs open
      # makes the job perform as it is enqueued, in the request's own thread, so the
      # request ends with the turn; the composer clears on submit-end, and that is
      # what this waits for.
      def submit_agent_message(content, wait: 30)
        perform_enqueued_jobs do
          fill_in "content", with: content
          click_on "Send"
          assert_field "content", with: "", wait: wait
        end
      rescue Minitest::Assertion
        flunk "the agent did not reply to #{content.inspect} within #{wait} seconds"
      end

      # The text is in one of the agent's replies on the page.
      def assert_agent_response_contains(text, wait: 5)
        assert_selector "[data-role=assistant]", text: text, wait: wait
      end

      def assert_no_agent_response_contains(text)
        assert_no_selector "[data-role=assistant]", text: text
      end
    end
  end
end

ActiveSupport.on_load(:action_dispatch_system_test_case) do
  include FusionAgent::Testing::ConversationHelpers
end
