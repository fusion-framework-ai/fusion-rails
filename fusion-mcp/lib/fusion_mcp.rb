# frozen_string_literal: true

require "fusion_mcp/version"
require "mcp"
require "doorkeeper"
require "fusion_mcp/authorization_server"

# fusion-mcp ships the usage rules for MCP, installed beside fusion-rails' own.
require "fusion_skills"
FusionSkills.register "fusion-mcp", File.expand_path("../skills", __dir__),
  version: FusionMcp::VERSION, rules: File.expand_path("../rules", __dir__)

require "fusion_mcp/railtie" if defined?(Rails::Railtie)
