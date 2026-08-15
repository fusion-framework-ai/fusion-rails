
# Tests never call a provider (opening a conversation only stamps the model),
# but RubyLLM checks a key is present before resolving one. Dummies let the
# suite run with no credentials; real keys in the environment still win.
RubyLLM.config.anthropic_api_key ||= "test"
RubyLLM.config.openai_api_key ||= "test"
Rails.application.config.fusion_agent.gemini_api_key ||= "test"
