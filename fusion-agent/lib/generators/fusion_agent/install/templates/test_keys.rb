
# Tests never reach a provider (recorded turns replay), but RubyLLM checks a key
# is configured before it sends anything, replay included. Dummies let the suite
# run with no credentials; real keys in the environment still win.
RubyLLM.config.anthropic_api_key ||= "test"
RubyLLM.config.openai_api_key ||= "test"
RubyLLM.config.gemini_api_key ||= "test"
RubyLLM.config.elevenlabs_api_key ||= "test"
