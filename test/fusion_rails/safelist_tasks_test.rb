# frozen_string_literal: true

require "test_helper"
require "rake"

# A safelist is the gem's views concatenated, built in this repository and copied into
# an application by its installer. A safelist task in an application would rewrite the
# installed gem instead, so the rake files the railties load into an application have
# none, and the copied file does not tell the application to run one.
class SafelistTasksTest < ActiveSupport::TestCase
  ROOT = File.expand_path("../..", __dir__)

  RAKE_FILES = %w[ lib/tasks/fusion_logo.rake lib/tasks/fusion_skills.rake fusion-agent/lib/tasks/fusion_agent.rake fusion-mcp/lib/tasks/fusion_mcp.rake ]
  SAFELISTS = %w[
    lib/generators/auto_controller/templates/tailwind/fusion-auto-controller.html
    fusion-agent/lib/generators/fusion_agent/install/templates/fusion-agent.html
    fusion-mcp/lib/generators/fusion_mcp/install/templates/fusion-mcp.html
  ]

  test "an application has no safelist task" do
    application = Rake::Application.new
    previous, Rake.application = Rake.application, application
    RAKE_FILES.each { |file| load File.join(ROOT, file) }

    assert_empty application.tasks.map(&:name).grep(/safelist/)
  ensure
    Rake.application = previous
  end

  test "the safelist an application receives does not tell it to run a safelist task" do
    SAFELISTS.each do |file|
      assert_no_match %r{bin/rails \w+:safelist}, File.read(File.join(ROOT, file)), file
    end
  end

  # A class a view uses and the shipped safelist lacks is never built in an
  # application. Each task rebuilds its file in place; the committed copy is put back.
  { "Rakefile" => "auto_controller:safelist", "fusion-agent/Rakefile" => "fusion_agent:safelist",
    "fusion-mcp/Rakefile" => "fusion_mcp:safelist" }
    .zip(SAFELISTS).each do |(rakefile, task), safelist|
      test "the shipped #{File.basename(safelist)} is the one #{task} builds" do
        target = File.join(ROOT, safelist)
        shipped = File.read(target)

        application = Rake::Application.new
        previous, Rake.application = Rake.application, application
        load File.join(ROOT, rakefile)
        capture_io { application[task].invoke }

        assert File.read(target) == shipped, "#{safelist} is stale: run `rake #{task}` and commit it"
      ensure
        Rake.application = previous
        File.write(target, shipped) if shipped
      end
    end
end
