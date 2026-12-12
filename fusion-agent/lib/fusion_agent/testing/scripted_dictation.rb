# frozen_string_literal: true

require "websocket/driver"

module FusionAgent
  module Testing
    # Stands in for the transcription model while a test runs, so a test of dictation
    # needs neither a provider nor a recording of one. Whatever is dictated inside the
    # block comes out as the text; everything else runs as it does in production:
    # the policy check, the reply form and, for a realtime model, the socket.
    #
    #   script_dictation("Which invoices has Acme been issued?") do
    #     hold_space_and_speak
    #     assert_field "content", with: "Which invoices has Acme been issued?"
    #   end
    module ScriptedDictation
      SOCKET_PATH = "/fusion_agent/scripted_dictation"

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

      # The one place every recorded transcription passes through. Without a script,
      # it is RubyLLM's own.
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

      # A live dictation's socket is the provider's. With a script, it is the test
      # server's own, which answers as the provider does.
      module LiveOverride
        def socket_url
          if ScriptedDictation.text
            ScriptedDictation.asked = true
            "#{ScriptedDictation.server.sub(/\Ahttp/, "ws")}#{SOCKET_PATH}?scripted=true"
          else
            super
          end
        end
      end

      def self.server
        if defined?(Capybara) && Capybara.current_session.server
          Capybara.current_session.server.base_url
        else
          "http://www.example.com"
        end
      end

      # Speaks the provider's protocol: half the text once audio arrives, and all of
      # it when a piece of audio says the dictation is over.
      class Socket
        attr_reader :env

        def self.call(env) = new(env).call

        def initialize(env)
          @env = env
        end

        def call
          @io = env["rack.hijack"].call
          driver = WebSocket::Driver.rack(self)
          driver.on(:message) { |event| answer(driver, JSON.parse(event.data)) }
          Thread.new { serve(driver) }
          [ -1, {}, [] ]
        end

        def url = "ws://#{env["HTTP_HOST"]}#{env["REQUEST_URI"]}"

        def write(data) = @io.write(data)

        private
          def serve(driver)
            driver.start
            say driver, message_type: "session_started", session_id: "scripted", config: {}
            loop { driver.parse(@io.readpartial(4096)) }
          rescue EOFError, IOError, SystemCallError
            nil
          ensure
            @io.close
          end

          def answer(driver, chunk)
            text = ScriptedDictation.text.to_s
            if chunk["commit"]
              say driver, message_type: "committed_transcript", text: text
            elsif !@heard
              @heard = true
              say driver, message_type: "partial_transcript", text: text.split.then { |words| words.first(words.size / 2).join(" ") }
            end
          end

          def say(driver, message) = driver.text(message.to_json)
      end
    end
  end
end

RubyLLM::Provider.prepend(FusionAgent::Testing::ScriptedDictation::ProviderOverride)
Fusion::Agent::LiveDictation.prepend(FusionAgent::Testing::ScriptedDictation::LiveOverride)

# The application under test serves the socket, so the browser reaches it as it does
# every page. The route joins those already drawn, and is drawn again whenever they are.
if Rails.application
  scripted_socket = proc do
    get FusionAgent::Testing::ScriptedDictation::SOCKET_PATH, to: FusionAgent::Testing::ScriptedDictation::Socket
  end
  routes = Rails.application.routes
  routes.prepend(&scripted_socket)
  begin
    routes.disable_clear_and_finalize = true
    routes.draw(&scripted_socket)
  ensure
    routes.disable_clear_and_finalize = false
  end
end

ActiveSupport.on_load(:active_support_test_case) do
  include FusionAgent::Testing::ScriptedDictation
end
