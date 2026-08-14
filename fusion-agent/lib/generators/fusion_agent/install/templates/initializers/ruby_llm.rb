RubyLLM.configure do |config|
  config.anthropic_api_key = ENV.fetch("ANTHROPIC_API_KEY", nil)
  config.openai_api_key = ENV.fetch("OPENAI_API_KEY", nil)

  # DEFAULT_AGENT_MODEL rides config.fusion_agent (the railtie reads the ENV);
  # the fallback here is the app's own choice of house model.
  config.default_model = Rails.application.config.fusion_agent.default_model.presence || "claude-opus-5"

  config.use_new_acts_as = true
  config.model_registry_class = "Fusion::Agent::LlmModel"
  config.logger = Rails.logger
end
