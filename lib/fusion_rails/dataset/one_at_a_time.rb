# frozen_string_literal: true

require "concurrent/atomic/semaphore"
require "rack/body_proxy"

module FusionRails
  class Dataset
    # A stream keeps one of the web server's threads until the service has read it all, so
    # each process sends one at a time and keeps the others for the application's users.
    class OneAtATime
      STREAM = Concurrent::Semaphore.new(1)

      # Not every server closes a body that raised, so this does. Rails no longer reports an
      # error by then, so this does too, except when sending failed: the client left.
      class Body < Rack::BodyProxy
        def each
          sending = false
          @body.each do |lines|
            sending = true
            yield lines
            sending = false
          end
        rescue => error
          Rails.error.report(error, handled: false) unless sending
          raise
        ensure
          close
        end
      end

      def initialize(app)
        @app = app
      end

      def call(env)
        return [ 503, { "retry-after" => "1" }, [] ] unless STREAM.try_acquire

        begin
          status, headers, body = @app.call(env)
          answered = true
          [ status, headers, Body.new(body) { STREAM.release } ]
        ensure
          STREAM.release unless answered
        end
      end
    end
  end
end
