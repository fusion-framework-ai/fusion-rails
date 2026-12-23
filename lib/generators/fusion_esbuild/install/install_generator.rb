# frozen_string_literal: true

require "rails/generators"
require "json"
require "fusion_esbuild"

module FusionEsbuild
  # Bundles the application's JavaScript with esbuild in place of the import map: Rails'
  # own esbuild install, then what a Fusion application needs besides. Fusion's three
  # layouts load the bundle, and the build writes the file that registers Fusion's
  # Stimulus controllers before esbuild runs.
  #
  # Front door: `bin/rails fusion_esbuild:install`.
  class InstallGenerator < Rails::Generators::Base
    LAYOUTS = %w[ application auto auth ].map { |name| "app/views/layouts/#{name}.html.erb" }.freeze
    INCLUDE_TAG = %(<%= javascript_include_tag "application", "data-turbo-track": "reload", type: "module" %>)
    IMPORTMAP_TAG = "<%= javascript_importmap_tags %>"
    BUILD_PREFIX = "bin/rails fusion_esbuild:controllers && NODE_PATH=node_modules "

    def add_jsbundling
      return if File.read(File.join(destination_root, "Gemfile")).include?("jsbundling-rails")

      gem "jsbundling-rails"
      # The generator runs inside the bundle as it was, which has no jsbundling-rails,
      # and a command it starts would load that bundle first and stop there.
      Bundler.with_unbundled_env { run "bundle install --quiet" }
    end

    # The bundle resolves ./controllers as a file; the import map resolved "controllers"
    # as a pin.
    def import_controllers_from_files
      gsub_file "app/javascript/application.js", %r{^// Configure your import map.*$}, "// Entry point for the build script in your package.json"
      gsub_file "app/javascript/application.js", %(import "controllers"), %(import "./controllers")
      return if File.read(File.join(destination_root, "app/javascript/application.js")).include?(%(import "./fusion/controllers"))

      append_to_file "app/javascript/application.js", %(import "./fusion/controllers"\n)
    end

    def list_the_applications_controllers
      rails_command "stimulus:manifest:update"
    end

    # Rails' installer adds packages with yarn, so yarn's lockfile is the one that
    # holds them. npm's, written when Playwright was installed, would disagree with it,
    # and yarn warns while both are there.
    def install_packages_with_yarn_only
      remove_file "package-lock.json"
      return unless File.exist?(File.join(destination_root, ".github/workflows/ci.yml"))

      gsub_file ".github/workflows/ci.yml", "cache: npm", "cache: yarn"
      gsub_file ".github/workflows/ci.yml", /^(\s*)npm ci$/, '\1yarn install --frozen-lockfile'
    end

    def add_hotwire_packages
      run "yarn add @hotwired/turbo-rails @hotwired/stimulus"
    end

    # The import map pinned Lexxy from its gem; the bundle takes it from its package.
    def import_lexxy_from_its_package
      return unless File.read(File.join(destination_root, "app/javascript/application.js")).include?(%(import "lexxy"))

      gsub_file "app/javascript/application.js", %(import "lexxy"), %(import "@37signals/lexxy")
      run "yarn add @37signals/lexxy @rails/activestorage"
    end

    # Before Rails' installer, whose first build would otherwise find Fusion's
    # controllers neither written nor able to resolve Stimulus from the gems' folders.
    def install_esbuild
      rails_command "fusion_esbuild:controllers"
      run "NODE_PATH=node_modules bin/rails javascript:install:esbuild"
    end

    def write_fusions_controllers_on_every_build
      package = JSON.parse(File.read(File.join(destination_root, "package.json")))
      build = package.dig("scripts", "build").to_s
      return if build.start_with?(BUILD_PREFIX)

      package["scripts"]["build"] = BUILD_PREFIX + build
      create_file "package.json", JSON.pretty_generate(package) + "\n", force: true
    end

    # Rails' installer adds the bundle to the application layout and leaves the import
    # map tags beside it. The auto and sign-in layouts are Fusion's, so it adds nothing.
    def load_the_bundle_in_the_layouts
      LAYOUTS.each do |layout|
        path = File.join(destination_root, layout)
        next unless File.exist?(path)

        if File.read(path).include?(INCLUDE_TAG)
          gsub_file layout, /^[ \t]*#{Regexp.escape(IMPORTMAP_TAG)}\n/, ""
        else
          gsub_file layout, IMPORTMAP_TAG, INCLUDE_TAG
        end
      end
    end

    # What `rails new --javascript esbuild` writes into the Dockerfile and Rails'
    # installer does not: Node and yarn to build the bundle, and the packages, which
    # the image then drops.
    def build_the_bundle_in_the_dockerfile
      dockerfile = File.join(destination_root, "Dockerfile")
      return if !File.exist?(dockerfile) || File.read(dockerfile).include?("NODE_VERSION")

      gsub_file "Dockerfile", "# Install packages needed to build gems\n", "# Install packages needed to build gems and node modules\n"
      gsub_file "Dockerfile", /(?<=apt-get install --no-install-recommends -y )build-essential[^&]*?(?= &&)/ do |packages|
        (packages.split + %w[ node-gyp python-is-python3 ]).sort.join(" ")
      end
      inject_into_file "Dockerfile", <<~DOCKER, before: "# Install application gems\n"
        # Install JavaScript dependencies
        ARG NODE_VERSION=#{installed_version("node")}
        ARG YARN_VERSION=#{installed_version("yarn")}
        ENV PATH=/usr/local/node/bin:$PATH
        RUN curl -sL https://github.com/nodenv/node-build/archive/master.tar.gz | tar xz -C /tmp/ && \\
            /tmp/node-build-master/bin/node-build "${NODE_VERSION}" /usr/local/node && \\
            npm install -g yarn@$YARN_VERSION && \\
            rm -rf /tmp/node-build-master

      DOCKER
      inject_into_file "Dockerfile", <<~DOCKER, before: "# Copy application code\n"
        # Install node modules
        COPY package.json yarn.lock ./
        RUN yarn install --immutable

      DOCKER
      inject_into_file "Dockerfile", "\nRUN rm -rf node_modules\n", after: "RUN SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile\n"
    end

    # It holds paths to the gems on this machine, and every build writes it again.
    def ignore_the_written_controllers
      append_to_file ".gitignore", "\n/#{FusionEsbuild::CONTROLLERS_FILE}\n" unless
        File.read(File.join(destination_root, ".gitignore")).include?(FusionEsbuild::CONTROLLERS_FILE)
    end

    def build
      run "yarn build"
    end

    private
      # As Rails writes it: the version on this machine, which built the bundle.
      def installed_version(command)
        `#{command} --version`[/\d+\.\d+\.\d+/] || "latest"
      end
  end
end
