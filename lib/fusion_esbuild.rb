# frozen_string_literal: true

require "fileutils"
require "active_support/core_ext/string/inflections"

# Fusion's Stimulus controllers live in its gems and reach the page through the import
# map, which each gem's config/importmap.rb adds its controller folder to. A bundle
# never reads the import map, so an application that bundles with esbuild registers
# the controllers from a file of its own. The pins already list them, so the file is
# written from the pins on every build, and a controller a new version of Fusion adds
# is registered with no change to the application.
module FusionEsbuild
  CONTROLLERS_FILE = "app/javascript/fusion/controllers.js"

  # The controller folders the import map pins, but for the application's own, which
  # its Stimulus manifest registers. The gems may be installed inside the application,
  # in vendor/bundle, so they are told apart by app/javascript, not by the root.
  def self.gem_controller_folders(importmap, root:)
    own = File.join(root, "app/javascript")
    importmap.directories.keys.map { |dir| File.expand_path(dir, root) }
      .reject { |dir| dir == own || dir.start_with?("#{own}/") }
  end

  def self.controllers_js(folders)
    controllers = folders.flat_map do |folder|
      Dir.glob("#{folder}/**/*_controller.js").sort.map do |path|
        name = path.delete_prefix("#{folder}/").delete_suffix("_controller.js")
        [ path, name.tr("_", "-").gsub("/", "--"), "#{name.camelize.gsub("::", "__")}Controller" ]
      end
    end

    <<~JS
      // Written by bin/rails fusion_esbuild:controllers on every build. Do not edit.
      import { application } from "../controllers/application"

      #{controllers.map { |path, _, klass| %(import #{klass} from "#{path}") }.join("\n")}

      #{controllers.map { |_, identifier, klass| %(application.register("#{identifier}", #{klass})) }.join("\n")}
    JS
  end

  def self.write_controllers(importmap, root:)
    path = File.join(root, CONTROLLERS_FILE)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, controllers_js(gem_controller_folders(importmap, root: root)))
  end
end
