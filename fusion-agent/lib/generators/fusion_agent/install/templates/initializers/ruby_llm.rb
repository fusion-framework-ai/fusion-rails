RubyLLM.configure do |config|
  config.anthropic_api_key = ENV.fetch("ANTHROPIC_API_KEY", nil)
  config.openai_api_key = ENV.fetch("OPENAI_API_KEY", nil)
  config.gemini_api_key = ENV.fetch("GEMINI_API_KEY", nil)
  config.elevenlabs_api_key = ENV.fetch("ELEVENLABS_API_KEY", nil)

  # DEFAULT_AGENT_MODEL rides config.fusion_agent (the railtie reads the ENV);
  # the fallback here is the app's own choice of house model.
  config.default_model = Rails.application.config.fusion_agent.default_model.presence || "claude-opus-5-5"

  config.logger = Rails.logger
end
