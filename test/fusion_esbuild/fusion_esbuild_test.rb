# frozen_string_literal: true

require "test_helper"
require "fusion_esbuild"

class FusionEsbuildTest < ActiveSupport::TestCase
  Importmap = Struct.new(:directories)

  setup do
    @root = Dir.mktmpdir("app")
    @gem = Dir.mktmpdir("gem")
    FileUtils.mkdir_p("#{@gem}/controllers/admin")
    %w[ tabs row_link admin/user_menu ].each { |name| FileUtils.touch("#{@gem}/controllers/#{name}_controller.js") }
    FileUtils.touch("#{@gem}/controllers/helpers.js")
    @importmap = Importmap.new({ "#{@gem}/controllers" => nil, "app/javascript/controllers" => nil })
  end

  teardown { FileUtils.rm_rf([ @root, @gem ]) }

  test "registers every controller the gems pin, under the identifier the import map gave it" do
    FusionEsbuild.write_controllers(@importmap, root: @root)
    js = File.read(File.join(@root, "app/javascript/fusion/controllers.js"))

    assert_includes js, %(import RowLinkController from "#{@gem}/controllers/row_link_controller.js")
    assert_includes js, %(application.register("row-link", RowLinkController))
    assert_includes js, %(application.register("tabs", TabsController))
    assert_includes js, %(application.register("admin--user-menu", Admin__UserMenuController))
    assert_not_includes js, "helpers"
  end

  test "registers the controllers of a gem installed inside the application" do
    vendored = File.join(@root, "vendor/bundle/fusion-rails/app/javascript/controllers")
    FileUtils.mkdir_p(vendored)
    FileUtils.touch("#{vendored}/clipboard_controller.js")

    FusionEsbuild.write_controllers(Importmap.new({ vendored => nil, "app/javascript/controllers" => nil }), root: @root)

    assert_includes File.read(File.join(@root, "app/javascript/fusion/controllers.js")), %(application.register("clipboard", ClipboardController))
  end

  test "leaves the application's own controllers to its manifest" do
    FusionEsbuild.write_controllers(@importmap, root: @root)

    assert_not_includes File.read(File.join(@root, "app/javascript/fusion/controllers.js")), "app/javascript/controllers"
  end
end
