# frozen_string_literal: true

require "test_helper"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_system_tests/install/install_generator"

# Stands in for the driver gem, which this Rails-free suite does not carry. The generator
# reads an already-loaded constant in preference to requiring, so defining it here is
# enough to exercise the path that pins the npm CLI.
module Playwright
  COMPATIBLE_PLAYWRIGHT_VERSION = "9.9.9" unless defined?(COMPATIBLE_PLAYWRIGHT_VERSION)
end

class FusionSystemTestsGeneratorTest < Rails::Generators::TestCase
  tests FusionSystemTests::InstallGenerator
  destination File.expand_path("../tmp", __dir__)

  setup do
    prepare_destination
    write_gemfile
    write_gitignore
  end

  test "swaps Selenium for Playwright and writes the base case" do
    run_generator [ "--skip-bundle", "--skip-npm" ]

    assert_file "Gemfile", /gem ["']capybara-playwright-driver["']/
    refute_match(/selenium-webdriver/, read("Gemfile"))
    assert_file "test/system/application_system_test_case.rb", /driven_by :playwright/
    assert_file "test/system/application_system_test_case.rb", /playwright_cli_executable_path/
    assert_file "test/system/application_system_test_case.rb", /Capybara.enable_aria_label = true/
    assert_file "test/test_helpers/system_session_test_helper.rb", /def sign_in_as/
  end

  test "says what to run when npm is not on the path" do
    output = with_path("") { run_generator [ "--skip-bundle" ] }

    assert_match(/install Node, then: npm install && \.\/node_modules\/\.bin\/playwright install chromium/, output)
  end

  test "pins the npm CLI to the version the driver gem asks for" do
    run_generator [ "--skip-bundle", "--skip-npm" ]

    assert_file "package.json", /"playwright": "9\.9\.9"/
  end

  test "pins into an existing package.json and keeps what is there" do
    File.write(File.join(destination_root, "package.json"),
      %({\n  "name": "already-here",\n  "dependencies": { "bpmn-js": "1.0.0" }\n}\n))

    run_generator [ "--skip-bundle", "--skip-npm" ]

    manifest = JSON.parse(read("package.json"))
    assert_equal "already-here", manifest["name"]
    assert_equal "1.0.0", manifest.dig("dependencies", "bpmn-js")
    assert_equal "9.9.9", manifest.dig("devDependencies", "playwright")
  end

  test "ignores node_modules once, however often it runs" do
    run_generator [ "--skip-bundle", "--skip-npm" ]
    run_generator [ "--skip-bundle", "--skip-npm", "--force" ]

    assert_equal 1, File.read(File.join(destination_root, ".gitignore")).scan("/node_modules").length
  end

  test "adds the browser steps to the system-test job and nowhere else" do
    write_ci_workflow

    run_generator [ "--skip-bundle", "--skip-npm" ]

    workflow = File.read(File.join(destination_root, ".github/workflows/ci.yml"))
    assert_equal 1, workflow.scan("playwright install").length
    assert_operator workflow.index("system-test:"), :<, workflow.index("Set up Node")
    assert_match(/Set up Ruby\n(?:.*\n)*?      - name: Set up Node/, workflow)
    assert_equal 1, workflow.scan("Set up Node").length, "the browser belongs to the system-test job alone"
  end

  test "says what to do when the workflow is not shaped the way it expects" do
    File.write(File.join(destination_root, ".github/workflows/ci.yml"), "jobs:\n  build:\n    steps: []\n") if
      FileUtils.mkdir_p(File.join(destination_root, ".github/workflows"))

    output = run_generator [ "--skip-bundle", "--skip-npm" ]

    assert_match "playwright install", output
    refute_match(/Set up Node/, read(".github/workflows/ci.yml"))
  end

  test "requires the recording setup instead of pasting it in" do
    write_test_helper

    run_generator [ "--skip-bundle", "--skip-npm" ]

    assert_file "test/test_helper.rb", %r{require "fusion_system_tests/vcr"}
    refute_match(/VCR\.configure/, read("test/test_helper.rb"))
  end

  test "requires it once, however often it runs" do
    write_test_helper

    run_generator [ "--skip-bundle", "--skip-npm" ]
    run_generator [ "--skip-bundle", "--skip-npm", "--force" ]

    assert_equal 1, read("test/test_helper.rb").scan(%(require "fusion_system_tests/vcr")).length
  end

  test "tells an app still carrying the pasted block to take it out" do
    write_test_helper %(VCR.configure do |config|\n  config.ignore_localhost = true\nend\n)

    output = run_generator [ "--skip-bundle", "--skip-npm" ]

    assert_match "configures VCR from an earlier install", output
    refute_match(%r{require "fusion_system_tests/vcr"}, read("test/test_helper.rb"))
  end

  test "says so when package.json pins a playwright the driver gem does not speak" do
    File.write(File.join(destination_root, "package.json"),
      %({\n  "devDependencies": { "playwright": "1.2.3" }\n}\n))

    output = run_generator [ "--skip-bundle", "--skip-npm" ]

    assert_match %(pins playwright "1.2.3"), output
    assert_match "9.9.9", output
  end

  test "says nothing when package.json already pins the version the driver gem speaks" do
    File.write(File.join(destination_root, "package.json"),
      %({\n  "devDependencies": { "playwright": "9.9.9" }\n}\n))

    refute_match(/playwright "9\.9\.9";/, run_generator([ "--skip-bundle", "--skip-npm" ]))
  end

  private
    def read(path)
      File.read(File.join(destination_root, path))
    end

    def write_gemfile
      File.write File.join(destination_root, "Gemfile"), <<~RUBY
        source "https://rubygems.org"

        group :test do
          gem "capybara"
          gem "selenium-webdriver"
        end
      RUBY
    end

    def write_test_helper(extra = "")
      FileUtils.mkdir_p File.join(destination_root, "test")
      File.write File.join(destination_root, "test/test_helper.rb"),
        %(ENV["RAILS_ENV"] ||= "test"\n) + extra
    end

    def write_gitignore
      File.write File.join(destination_root, ".gitignore"), "/log/*\n"
    end

    # Every job sets Ruby up with byte-identical lines, which is what a real workflow
    # looks like and what first sent the browser steps into all of them.
    def write_ci_workflow
      FileUtils.mkdir_p File.join(destination_root, ".github/workflows")
      File.write File.join(destination_root, ".github/workflows/ci.yml"), <<~YAML
        jobs:
          scan_ruby:
            steps:
              - name: Set up Ruby
                uses: ruby/setup-ruby@v1
                with:
                  bundler-cache: true

              - name: Scan
                run: bin/brakeman

          test:
            steps:
              - name: Set up Ruby
                uses: ruby/setup-ruby@v1
                with:
                  bundler-cache: true

              - name: Run Tests
                run: bin/rails test

          system-test:
            steps:
              - name: Set up Ruby
                uses: ruby/setup-ruby@v1
                with:
                  bundler-cache: true

              - name: Run System Tests
                run: bin/rails test:system
      YAML
    end

    def with_path(path)
      original = ENV["PATH"]
      ENV["PATH"] = path
      yield
    ensure
      ENV["PATH"] = original
    end
end
