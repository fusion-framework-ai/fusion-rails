# frozen_string_literal: true

require "test_helper"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_esbuild/install/install_generator"

# The commands the generator runs (bundle, yarn, Rails' esbuild installer) are recorded
# rather than run; what it writes into the application is checked as written. Rails'
# installer's own edit, the bundle tag in the application layout, is put in place by
# hand.
class FusionEsbuildGeneratorTest < Rails::Generators::TestCase
  class RecordingGenerator < FusionEsbuild::InstallGenerator
    def self.recorded = (@recorded ||= [])

    no_commands do
      def run(command, config = {}) = self.class.recorded << command
      def rails_command(command, options = {}) = self.class.recorded << "bin/rails #{command}"
    end
  end

  tests RecordingGenerator
  destination File.expand_path("../tmp/fusion_esbuild", __dir__)

  setup do
    prepare_destination
    RecordingGenerator.recorded.clear
    write "Gemfile", %(gem "rails"\n)
    write ".gitignore", "/log/*\n"
    write "package.json", %({ "scripts": { "build": "esbuild app/javascript/*.* --bundle" } })
    write "app/javascript/application.js",
      %(// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails\nimport "@hotwired/turbo-rails"\nimport "controllers"\n)
    write "app/views/layouts/application.html.erb",
      %(<head>\n    <%= javascript_importmap_tags %>\n    <%= javascript_include_tag "application", "data-turbo-track": "reload", type: "module" %>\n</head>\n)
    write "app/views/layouts/auto.html.erb", %(<head>\n    <%= javascript_importmap_tags %>\n</head>\n)
    write "app/views/layouts/auth.html.erb", %(<head>\n    <%= javascript_importmap_tags %>\n</head>\n)
    write "package-lock.json", "{}\n"
    write ".github/workflows/ci.yml", <<~YAML
      jobs:
        system-test:
          steps:
            - uses: actions/setup-node@v4
              with:
                cache: npm
            - run: |
                npm ci
                ./node_modules/.bin/playwright install --with-deps chromium
    YAML
    write "Dockerfile", <<~DOCKER
      FROM base AS build

      # Install packages needed to build gems
      RUN apt-get update -qq && \\
          apt-get install --no-install-recommends -y build-essential git libvips libyaml-dev pkg-config && \\
          rm -rf /var/lib/apt/lists /var/cache/apt/archives

      # Install application gems
      COPY Gemfile Gemfile.lock ./
      RUN bundle install

      # Copy application code
      COPY . .

      # Precompiling assets for production without requiring secret RAILS_MASTER_KEY
      RUN SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile

      FROM base
    DOCKER
  end

  test "runs Rails' esbuild install after Fusion's controllers are written" do
    run_generator

    assert_equal [ "bundle install --quiet", "bin/rails stimulus:manifest:update",
      "yarn add @hotwired/turbo-rails @hotwired/stimulus", "bin/rails fusion_esbuild:controllers",
      "NODE_PATH=node_modules bin/rails javascript:install:esbuild", "yarn build" ], RecordingGenerator.recorded
    assert_file "Gemfile", /gem "jsbundling-rails"/
  end

  test "imports the application's controllers and Fusion's from files" do
    run_generator

    assert_file "app/javascript/application.js",
      %(// Entry point for the build script in your package.json\nimport "@hotwired/turbo-rails"\nimport "./controllers"\nimport "./fusion/controllers"\n)
  end

  test "an application with comments takes Lexxy from its package, where the import map pinned its gem" do
    File.write(File.join(destination_root, "app/javascript/application.js"), %(import "controllers"\nimport "lexxy"\n))
    run_generator

    assert_includes RecordingGenerator.recorded, "yarn add @37signals/lexxy @rails/activestorage"
    assert_file "app/javascript/application.js", /^import "@37signals\/lexxy"$/
  end

  test "every build writes Fusion's controllers before esbuild runs" do
    run_generator

    assert_file "package.json" do |package|
      assert_equal "bin/rails fusion_esbuild:controllers && NODE_PATH=node_modules esbuild app/javascript/*.* --bundle",
        JSON.parse(package).dig("scripts", "build")
    end
  end

  test "every layout loads the bundle, and none the import map" do
    run_generator

    %w[ application auto auth ].each do |layout|
      assert_file "app/views/layouts/#{layout}.html.erb" do |content|
        assert_no_match(/javascript_importmap_tags/, content)
        assert_equal 1, content.scan("javascript_include_tag").size, "#{layout} loads the bundle once"
      end
    end
  end

  test "keeps the written controllers out of git" do
    run_generator

    assert_file ".gitignore", %r{^/app/javascript/fusion/controllers\.js$}
  end

  test "the Dockerfile installs Node and yarn to build the bundle, and drops the packages after" do
    run_generator

    assert_file "Dockerfile" do |dockerfile|
      assert_match(/^# Install packages needed to build gems and node modules$/, dockerfile)
      assert_match(/-y build-essential git libvips libyaml-dev node-gyp pkg-config python-is-python3 &&/, dockerfile)
      assert_match(/^ARG NODE_VERSION=\S+\nARG YARN_VERSION=\S+$/, dockerfile)
      assert_match(/^RUN yarn install --immutable\n\n# Copy application code$/, dockerfile)
      assert_match(/assets:precompile\n\nRUN rm -rf node_modules$/, dockerfile)
      assert dockerfile.index("NODE_VERSION") < dockerfile.index("# Install application gems")
    end
  end

  test "yarn is the only package manager, in CI too" do
    run_generator

    assert_no_file "package-lock.json"
    assert_file ".github/workflows/ci.yml" do |ci|
      assert_match(/cache: yarn/, ci)
      assert_match(/^\s+yarn install --frozen-lockfile\n\s+\.\/node_modules/, ci)
      assert_no_match(/npm/, ci)
    end
  end

  test "running it again changes nothing" do
    run_generator
    first = %w[ Gemfile package.json .gitignore app/javascript/application.js Dockerfile .github/workflows/ci.yml ].to_h { |path| [ path, read(path) ] }

    run_generator

    first.each { |path, content| assert_equal content, read(path), path }
  end

  private
    def write(path, content)
      FileUtils.mkdir_p(File.dirname(File.join(destination_root, path)))
      File.write(File.join(destination_root, path), content)
    end

    def read(path) = File.read(File.join(destination_root, path))
end
