# frozen_string_literal: true

# Helpers for testing agents: script the model's responses so a turn needs no
# provider (any test), script what a dictation transcribes to (any test), and send
# a message and read the reply on the page (system tests).
#
#   # test/test_helper.rb
#   require "fusion_agent/testing"
#
# Each file includes itself into the tests it serves as it loads.
require "fusion_agent/testing/conversation_helpers"
require "fusion_agent/testing/scripted_responses"
require "fusion_agent/testing/scripted_dictation"
