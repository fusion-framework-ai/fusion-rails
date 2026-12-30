require_relative "lib/fusion_mcp/version"

version = File.read(File.expand_path("../FUSION_VERSION", __dir__)).strip
repository = "https://github.com/fusion-framework-ai/fusion-rails"

Gem::Specification.new do |spec|
  spec.name = "fusion-mcp"
  spec.version = version
  spec.required_ruby_version = FusionMcp::MINIMUM_RUBY_VERSION
  spec.authors = ["Craig Davidson"]
  spec.email = ["craig@fusionframework.ai"]
  spec.homepage = "https://fusionrails.org"
  spec.summary = "Offers a Fusion application's models to an MCP client, such as Claude."
  spec.description = <<~DESC
    fusion-mcp serves the models that declare `has_auto_controller mcp:` over the
    Model Context Protocol, at one endpoint. Each tool runs the model's own auto
    controller action as the user who signed the client in, so the scope, the
    policy and the JSON are those of the application's API. The user signs a
    client in with OAuth or sends an access token.
  DESC

  spec.license = "MIT"

  spec.metadata = {
    "bug_tracker_uri"       => "#{repository}/issues",
    "changelog_uri"         => "#{repository}/blob/v#{version}/fusion-mcp/CHANGELOG.md",
    "documentation_uri"     => "https://guides.fusionrails.org/v#{version.split('.').first(2).join('.')}/",
    "source_code_uri"       => "#{repository}/tree/v#{version}/fusion-mcp",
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
  # The official SDK speaks the protocol (Fusion::Mcp::Server).
  spec.add_dependency "mcp", "~> 1.13"
  # The authorization server an MCP client signs in through. 6.0 is the first with the
  # client ID metadata documents and resource indicators that MCP asks for.
  spec.add_dependency "doorkeeper", ">= 6.0.0.rc4", "< 7"

  spec.add_development_dependency "rake"
end
