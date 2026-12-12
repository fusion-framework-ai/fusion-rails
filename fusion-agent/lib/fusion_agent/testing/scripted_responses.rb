# frozen_string_literal: true

require "securerandom"

module FusionAgent
  module Testing
    # Stands in for the language model while a test runs, so a test of an agent turn
    # needs neither a provider nor a recording. Each response in the script answers
    # one request to the model, in order; everything else in the turn runs as it
    # does in production: the job, the tool calls into the engager, the stored
    # messages, the proposals and the broadcasts.
    #
    #   script_agent_responses(
    #     agent_tool_call(:find_people, query: "Ringo"),
    #     agent_reply("Ringo Starr is in Apple Corps.")
    #   ) do
    #     submit_agent_message "Who is Ringo?"
    #     assert_agent_response_contains "Ringo Starr"
    #   end
    module ScriptedResponses
      Reply = Data.define(:text)
      ToolCall = Data.define(:name, :arguments)

      def agent_reply(text) = Reply.new(text)
      def agent_tool_call(name, **arguments) = ToolCall.new(name.to_s, arguments)

      # The script is shared across threads: a system test's turn runs in the
      # server's thread, not the test's.
      def script_agent_responses(*responses)
        script = Script.new(responses)
        Script.current = script
        yield
        flunk script.overrun_message if script.overrun?
        flunk script.unused_message if script.unused.any?
      ensure
        Script.current = nil
      end

      class Script
        MUTEX = Mutex.new

        class << self
          attr_accessor :current
        end

        attr_reader :unused

        def initialize(responses)
          @unused = responses.dup
          @asked = []
        end

        # The next response, as RubyLLM's provider returns it. The judge that checks a
        # conversation's first reply always hears yes: it asks the model after every
        # first reply, and a test of the conversation should not have to answer it.
        def answer(messages, model:)
          MUTEX.synchronize do
            if judging?(messages)
              message_for(Reply.new({ verdict: "yes" }.to_json), model)
            else
              @asked << last_question(messages)
              message_for(@unused.shift, model)
            end
          end
        end

        def overrun? = @overrun

        def overrun_message
          "The agent asked the model #{@asked.size} times, but the script holds fewer responses. " \
            "The request it had no response for followed: #{@asked.last.inspect}"
        end

        def unused_message
          "The agent asked the model #{@asked.size} times, so #{@unused.size} scripted " \
            "#{@unused.size == 1 ? "response was" : "responses were"} never used: #{@unused.inspect}"
        end

        private

        def judging?(messages)
          judge = Fusion::Agent::Agents::ResponsivenessJudgeAgent.instructions
          messages.any? { |message| message.role == :system && text_of(message).include?(judge) }
        end

        def text_of(message)
          message.content.respond_to?(:text) ? message.content.text.to_s : message.content.to_s
        end

        def last_question(messages)
          text_of(messages.reverse.find { |message| message.role == :user || message.role == :tool } || RubyLLM::Message.new(role: :user, content: ""))
        end

        def message_for(response, model)
          case response
          when Reply
            RubyLLM::Message.new(role: :assistant, content: response.text, model: model, input_tokens: 0, output_tokens: 0)
          when ToolCall
            id = "call_#{SecureRandom.hex(6)}"
            call = RubyLLM::ToolCall.new(id: id, name: response.name, arguments: response.arguments)
            RubyLLM::Message.new(role: :assistant, content: "", tool_calls: { id => call }, model: model, input_tokens: 0, output_tokens: 0)
          else
            @overrun = true
            raise ArgumentError, "the script has no response left for this request"
          end
        end
      end

      # The one place every request to the model passes through. Without a script, it
      # is RubyLLM's own.
      module ProviderOverride
        def complete(messages, model:, **, &on_chunk)
          script = Script.current
          if script
            script.answer(messages, model: model).tap { |response| stream_scripted(response, &on_chunk) if on_chunk }
          else
            super
          end
        end

        private

        # Word by word, as a provider sends a reply, so the page's streaming runs in the
        # test. Named apart from RubyLLM's methods: this module is prepended to its provider.
        def stream_scripted(response)
          response.content.to_s.scan(/\S+\s*/) do |words|
            yield RubyLLM::Chunk.new(role: :assistant, content: words, model: response.model)
          end
        end
      end
    end
  end
end

RubyLLM::Provider.prepend(FusionAgent::Testing::ScriptedResponses::ProviderOverride)

ActiveSupport.on_load(:active_support_test_case) do
  include FusionAgent::Testing::ScriptedResponses
end
