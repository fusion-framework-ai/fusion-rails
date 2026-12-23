require_relative "lib/fusion_agent/version"

version = File.read(File.expand_path("../FUSION_VERSION", __dir__)).strip
repository = "https://github.com/fusion-framework-ai/fusion-rails"

Gem::Specification.new do |spec|
  spec.name = "fusion-agent"
  spec.version = version
  spec.required_ruby_version = FusionAgent::MINIMUM_RUBY_VERSION
  spec.authors = ["Craig Davidson"]
  spec.email = ["craig@fusionframework.ai"]
  spec.homepage = "https://fusionrails.org"
  spec.summary = "The Fusion agent layer: conversations, tools, video analysis, and spend."
  spec.description = <<~DESC
    fusion-agent extends fusion-rails with the agent layer: conversational
    engagements with turn execution and conclusions, an agent persona DSL,
    auto-controller-backed tools, change proposals, video analysis, and a
    token-spend ledger. A host declares `include Fusion::Agent::Conversational`
    plus one persona; everything else — the chat UI, jobs, failure retries,
    broadcasts — ships with the gem, ActiveStorage-style: present in the host's
    runtime, absent from its tree.
  DESC

  spec.license = "MIT"

  spec.metadata = {
    "bug_tracker_uri"       => "#{repository}/issues",
    "changelog_uri"         => "#{repository}/blob/v#{version}/fusion-agent/CHANGELOG.md",
    "documentation_uri"     => "https://guides.fusionrails.org/v#{version.split('.').first(2).join('.')}/",
    "source_code_uri"       => "#{repository}/tree/v#{version}/fusion-agent",
    "rubygems_mfa_required" => "true"
  }

  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) || f.start_with?("test/")
    end
  end
  spec.require_paths = ["lib"]

  # Released together at one version, and only that pair is tested together.
  spec.add_dependency "fusion-rails", version
  # Pinned by major: 2.0 moved the registry, tool calls and usages into tables the
  # gem owns and dropped half the acts_as API with no deprecation first (#121).
  spec.add_dependency "ruby_llm", "~> 2.2"
  # The chat pane is broadcast on the engager's stream; proposals append and
  # remove themselves. Rails apps carry turbo-rails anyway — declaring it keeps
  # the gem honest about calling broadcast_action_to from its models.
  spec.add_dependency "turbo-rails"
  # The response job serializes turns with limits_concurrency — Solid Queue's
  # ActiveJob extension. Fusion apps run the Solid trio; declared for the same
  # honesty as turbo-rails.
  spec.add_dependency "solid_queue"
  # The official SDK speaks the protocol when a host offers its record tools to an
  # MCP client (Fusion::Agent::McpServer).
  spec.add_dependency "mcp", "~> 1.13"
  # The authorization server an MCP client signs in through. 6.0 is the first with the
  # client ID metadata documents and resource indicators that MCP asks for.
  spec.add_dependency "doorkeeper", ">= 6.0.0.rc4", "< 7"

  spec.add_development_dependency "rake"
end
