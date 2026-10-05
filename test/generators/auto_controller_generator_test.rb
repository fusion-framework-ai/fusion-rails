# frozen_string_literal: true

require "test_helper"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/auto_controller/auto_controller_generator"

# The views the generator installs come with the page assertions that read them,
# so a test can say assert_table_row without finding the require itself.
class AutoControllerGeneratorTest < Rails::Generators::TestCase
  tests AutoControllerGenerator
  destination File.expand_path("../tmp", __dir__)

  setup do
    prepare_destination
    FileUtils.mkdir_p(File.join(destination_root, "app/models"))
    File.write(File.join(destination_root, "app/models/application_record.rb"), "class ApplicationRecord < ActiveRecord::Base\nend\n")
    FileUtils.mkdir_p(File.join(destination_root, "config"))
    File.write(File.join(destination_root, "config/routes.rb"), "Rails.application.routes.draw do\nend\n")
    FileUtils.mkdir_p(File.join(destination_root, "test"))
    File.write(File.join(destination_root, "test/test_helper.rb"), "require \"rails/test_help\"\n")
  end

  test "the test helper requires the page assertions, once" do
    run_generator
    run_generator [ "--force" ]

    assert_equal 1, File.read(File.join(destination_root, "test/test_helper.rb")).scan('require "fusion_rails/testing"').length
  end

  test "an application without a test helper is left alone" do
    File.delete(File.join(destination_root, "test/test_helper.rb"))

    run_generator

    assert_no_file "test/test_helper.rb"
  end
end
