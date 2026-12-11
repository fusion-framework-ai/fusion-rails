# frozen_string_literal: true

module FusionAgent
  module Testing
    # Stands in for the transcription model while a test runs, so a test of dictation
    # needs neither a provider nor a recording of one. Whatever is recorded inside the
    # block is transcribed as the text; everything else runs as it does in
    # production: the upload, the policy check and the reply form.
    #
    #   script_dictation("Which invoices has Acme been issued?") do
    #     hold_space_and_speak
    #     assert_field "content", with: "Which invoices has Acme been issued?"
    #   end
    module ScriptedDictation
      # Shared across threads: a system test's request runs in the server's thread,
      # not the test's.
      class << self
        attr_accessor :text, :asked
      end

      def script_dictation(text)
        ScriptedDictation.text = text
        ScriptedDictation.asked = false
        yield
        flunk "Nothing was dictated, so the scripted dictation #{text.inspect} was never used." unless ScriptedDictation.asked
      ensure
        ScriptedDictation.text = nil
      end

      # The one place every transcription passes through. Without a script, it is
      # RubyLLM's own.
      module ProviderOverride
        def transcribe(audio_file, model:, **, &)
          if ScriptedDictation.text
            ScriptedDictation.asked = true
            RubyLLM::Transcription.new(text: ScriptedDictation.text, model: model_id_for(model))
          else
            super
          end
        end
      end
    end
  end
end

RubyLLM::Provider.prepend(FusionAgent::Testing::ScriptedDictation::ProviderOverride)

ActiveSupport.on_load(:active_support_test_case) do
  include FusionAgent::Testing::ScriptedDictation
end
