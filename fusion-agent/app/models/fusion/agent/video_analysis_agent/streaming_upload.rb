# Gemini's resumable upload, streamed from disk. RubyLLM's own upload reads the
# whole file into memory, which footage-sized files cannot afford; this does the
# one step RubyLLM cannot yet, and hands back RubyLLM's UploadedFile, so the
# message, the reuse check and the request are RubyLLM's as for any other file.
class Fusion::Agent::VideoAnalysisAgent
  module StreamingUpload
    extend self

    GEMINI = "https://generativelanguage.googleapis.com"
    PROCESSING_TIMEOUT = 15.minutes
    PROCESSING_INTERVAL = 5.seconds

    def gemini(path, mime_type: "video/mp4")
      key = RubyLLM.config.gemini_api_key.presence ||
        raise(RubyLLM::ConfigurationError, "gemini_api_key is not configured")

      session = connection(key, json_request: true).post("/upload/v1beta/files") do |request|
        request.headers["X-Goog-Upload-Protocol"] = "resumable"
        request.headers["X-Goog-Upload-Command"] = "start"
        request.headers["X-Goog-Upload-Header-Content-Length"] = File.size(path).to_s
        request.headers["X-Goog-Upload-Header-Content-Type"] = mime_type
        request.body = { file: { display_name: File.basename(path) } }
      end
      upload_url = session.headers["x-goog-upload-url"].presence ||
        raise(TerminalError, "Gemini returned no resumable upload URL")

      # No JSON request middleware: Faraday reads the body straight from the file.
      response = connection(key, json_request: false).post(upload_url) do |request|
        request.headers["Content-Length"] = File.size(path).to_s
        request.headers["X-Goog-Upload-Offset"] = "0"
        request.headers["X-Goog-Upload-Command"] = "upload, finalize"
        request.body = File.open(path, "rb")
      end
      active(response.body.dig("file", "name"))
    end

    private
      # Gemini processes video after the upload finishes; a reference before that
      # is refused.
      def active(name)
        deadline = Time.current + PROCESSING_TIMEOUT
        loop do
          file = RubyLLM::UploadedFile.find(name, provider: :gemini)
          return file if file.status == "ACTIVE"
          raise TerminalError, "Gemini could not process #{name}" if file.status == "FAILED"
          raise TerminalError, "#{name} was still processing after #{PROCESSING_TIMEOUT.inspect}" if Time.current > deadline

          sleep PROCESSING_INTERVAL
        end
      end

      def connection(key, json_request:)
        Faraday.new(url: GEMINI, headers: { "x-goog-api-key" => key }) do |faraday|
          faraday.request :json if json_request
          faraday.response :json
          faraday.response :raise_error
        end
      end
  end
end
