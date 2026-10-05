# frozen_string_literal: true

# Helpers for the conversation pane in system tests: send a message as the user
# would and read the agent's reply once it has arrived.
#
#   # test/test_helper.rb
#   require "fusion_agent/testing"
#
# The file includes itself into system tests as it loads.
require "fusion_agent/testing/conversation_helpers"
