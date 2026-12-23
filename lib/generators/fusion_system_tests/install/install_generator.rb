# frozen_string_literal: true

require "json"
require "rails/generators"

module FusionSystemTests
  # Installs the browser harness system tests run on.
  #
  # Playwright rather than Selenium, which mis-computes click coordinates and lets a
  # click silently miss an element that is topmost at its own centre — no exception, no
  # "click intercepted", nothing in the console.
  #
  # This is the one capability that needs Node. With npm on the PATH the generator
  # installs the package and the browser; without it, it says what to run.
  class InstallGenerator < Rails::Generators::Base
    source_root File.expand_path("templates", __dir__)

    class_option :skip_bundle, type: :boolean, default: false,
      desc: "Do not run bundle install after changing the Gemfile"
    class_option :skip_npm, type: :boolean, default: false,
      desc: "Do not run npm install or download the browser"

    # The system-test job, up to whatever job follows it, and the Ruby step within a job
    # up to the step after it. The job header is the only unique anchor in the file —
    # every job's Ruby step reads the same.
    SYSTEM_TEST_JOB = /^  system-test:.*?(?=^  \S|\z)/m
    RUBY_STEP = /^      - name: Set up Ruby\n(?:.*\n)*?(?=^      - name: )/

    def swap_the_driver_gem
      unless File.read(gemfile).include?("capybara-playwright-driver")
        gem "capybara-playwright-driver", group: :test
      end

      return unless File.read(gemfile).match?(/^\s*gem ["']selenium-webdriver["']/)

      # Nothing drives with it once the base case names :playwright, and it pulls a
      # browser stack of its own. An app still running Selenium tests keeps it by hand.
      gsub_file "Gemfile", /^\s*gem ["']selenium-webdriver["'].*\n/, ""
      say_status :remove, "selenium-webdriver from Gemfile", :green
    end

    # Recorded third-party HTTP is core test kit, not any capability's private
    # arrangement — a fusion app talks to providers sooner or later, and every
    # app records and replays the same way.
    def bring_vcr
      gem "vcr", group: :test unless File.read(gemfile).match?(/^\s*gem ["']vcr["']/)
      gem "webmock", group: :test unless File.read(gemfile).match?(/^\s*gem ["']webmock["']/)
    end

    # The generator runs inside the bundle as it was, which has no driver gem, and a
    # command it starts would load that bundle first and stop there.
    def install_the_driver_gem
      Bundler.with_unbundled_env { run "bundle install" } unless options[:skip_bundle]
    end

    # One line, because the configuration itself is the gem's. It used to be pasted in
    # whole, which made every later improvement to it — a filter for a new provider,
    # say — a copy somebody had to carry into each app by hand.
    REQUIRE_VCR = %(require "fusion_system_tests/vcr")

    def configure_vcr
      helper = File.join(destination_root, "test/test_helper.rb")
      unless File.exist?(helper)
        say_status :skip, "test/test_helper.rb not found — add `#{REQUIRE_VCR}` by hand", :yellow
        return
      end

      configured = File.read(helper)
      return if configured.include?(REQUIRE_VCR)

      # An app that installed before the gem owned this has the whole block inline.
      # It comes out by hand rather than here: the copy may have been edited, and this
      # generator cannot tell an edit from the original.
      if configured.include?("VCR.configure")
        say_status :stale, "test/test_helper.rb configures VCR from an earlier install — " \
          "replace that block, and the WebMock teardown under it, with `#{REQUIRE_VCR}`", :yellow
        return
      end

      append_to_file "test/test_helper.rb", "\n#{REQUIRE_VCR}\n"
    end

    # System tests run the app, its jobs, and the browser server in one process —
    # exactly where the async adapter delivers for real. The :test adapter delivers
    # nothing to a browser, which made a broadcast reply unassertable everywhere.
    def deliver_broadcasts_under_test
      cable = File.join(destination_root, "config/cable.yml")
      return unless File.exist?(cable)
      return unless File.read(cable).match?(/^test:\n  adapter: test\n/)

      gsub_file "config/cable.yml", /^test:\n  adapter: test\n/,
        "test:\n  adapter: async\n"
    end

    def copy_base_case
      template "application_system_test_case.rb", "test/system/application_system_test_case.rb"
    end

    # Travels with the base case that includes it rather than with the sign-in page it
    # drives, so installing system tests is one generator and not two in the right order.
    def copy_sign_in_helper
      copy_file "system_session_test_helper.rb", "test/test_helpers/system_session_test_helper.rb"
    end

    # The npm package and the driver gem speak a wire protocol to each other, so the
    # version is the gem's to state, not ours to paste. An app that pins it by hand ends
    # up debugging a protocol mismatch a year later.
    def pin_the_playwright_cli
      unless compatible_playwright_version
        say_status :skip, "package.json — could not read Playwright::COMPATIBLE_PLAYWRIGHT_VERSION", :yellow
        return
      end

      package = File.join(destination_root, "package.json")

      if File.exist?(package)
        pinned = File.read(package)[/"playwright"\s*:\s*"([^"]+)"/, 1]

        if pinned.nil?
          add_playwright_to package
        elsif pinned != compatible_playwright_version
          say_status :stale, %(package.json pins playwright "#{pinned}"; the driver gem speaks "#{compatible_playwright_version}"), :yellow
        end
      else
        create_file "package.json", <<~JSON
          {
            "name": "#{app_name}",
            "private": true,
            "devDependencies": {
              "playwright": "#{compatible_playwright_version}"
            }
          }
        JSON
      end
    end

    def ignore_node_modules
      return if File.exist?(gitignore) && File.read(gitignore).match?(%r{^/?node_modules})

      append_to_file ".gitignore", "\n/node_modules\n"
    end

    # Injected into the system-test job alone — the unit job runs no browser and should
    # not pay for one. Anchored on the Ruby step both fusion apps' workflows share; if an
    # app's workflow is shaped differently the steps are printed instead, because a
    # generator quietly rewriting somebody's CI is worse than one that asks.
    def add_ci_steps
      unless system_test_job_with_ruby_step?
        say_status :next, "add these steps to your system-test CI job:\n#{ci_steps}", :yellow
        return
      end
      return if File.read(ci_workflow).include?("playwright install")

      # Rewritten one job at a time rather than injected after the Ruby step, because
      # every job sets Ruby up with the same handful of lines — matching on those put
      # the browser into all five of them the first time this ran.
      gsub_file ci_workflow_path, SYSTEM_TEST_JOB do |job|
        job.sub(RUBY_STEP) { |ruby_step| ruby_step + ci_steps }
      end
    end

    INSTALL_THE_BROWSER = "npm install && ./node_modules/.bin/playwright install chromium"

    def install_the_browser
      return if options[:skip_npm]

      unless npm_on_the_path?
        say_status :next, "install Node, then: #{INSTALL_THE_BROWSER}", :yellow
        return
      end

      inside destination_root do
        run "npm install", abort_on_failure: true
        run "./node_modules/.bin/playwright install chromium", abort_on_failure: true
      end
    end

    private
      def npm_on_the_path?
        ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? { File.executable?(File.join(it, "npm")) }
      end

      # The directory, not Rails.application — npm wants a package name, the generator
      # runs before the app is necessarily booted, and the two agree in practice anyway.
      def app_name
        File.basename(destination_root)
      end

      # Through the parser rather than a gsub, so the file comes out well-formed whether
      # or not it had a devDependencies block.
      def add_playwright_to(package)
        manifest = JSON.parse(File.read(package))
        (manifest["devDependencies"] ||= {})["playwright"] = compatible_playwright_version
        create_file "package.json", JSON.pretty_generate(manifest) + "\n", force: true
      end

      def gemfile = File.join(destination_root, "Gemfile")
      def gitignore = File.join(destination_root, ".gitignore")
      def ci_workflow_path = ".github/workflows/ci.yml"
      def ci_workflow = File.join(destination_root, ci_workflow_path)

      # False when the workflow is not shaped the way fusion apps' workflows are, which
      # is the signal to print the steps rather than guess where they go.
      def system_test_job_with_ruby_step?
        return false unless File.exist?(ci_workflow)

        job = File.read(ci_workflow)[SYSTEM_TEST_JOB] or return false
        job.match?(RUBY_STEP)
      end

      def ci_steps
        File.read(File.join(self.class.source_root, "ci_steps.yml"))
      end

      # Read out of the driver gem rather than pinned here.
      def compatible_playwright_version
        return @compatible_playwright_version if defined?(@compatible_playwright_version)

        @compatible_playwright_version = version_in_process || version_from_subprocess
      end

      def version_in_process
        require "playwright" unless defined?(Playwright::COMPATIBLE_PLAYWRIGHT_VERSION)
        Playwright::COMPATIBLE_PLAYWRIGHT_VERSION
      rescue LoadError, NameError
        nil
      end

      # The gem was added to the Gemfile moments ago, so this process cannot load it —
      # only a subprocess running under the bundle that was just installed can.
      def version_from_subprocess
        read = Bundler.with_unbundled_env do
          `bundle exec ruby -e "require 'playwright'; print Playwright::COMPATIBLE_PLAYWRIGHT_VERSION" 2>/dev/null`
        end
        read.strip.presence
      rescue StandardError
        nil
      end
  end
end
