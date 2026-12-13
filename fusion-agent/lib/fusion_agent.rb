# frozen_string_literal: true

require "fusion_agent/version"
require "fusion_agent/deprecator"
require "ruby_llm"
require "mcp"
require "doorkeeper"
require "fusion_agent/model_catalogue"
require "fusion_agent/authorization_server"

# fusion-agent ships the usage rules for agents, installed beside fusion-rails' own.
require "fusion_skills"
FusionSkills.register "fusion-agent", File.expand_path("../skills", __dir__),
  version: FusionAgent::VERSION, rules: File.expand_path("../rules", __dir__)

require "fusion_agent/railtie" if defined?(Rails::Railtie)
