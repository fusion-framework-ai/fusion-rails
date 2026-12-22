# frozen_string_literal: true

require 'test_helper'
# The generator stamps a migration, so this file needs the constant the rest of the
# suite deliberately runs without.
require 'active_record'
require 'rails/generators'
require 'rails/generators/testing/behavior'
require 'rails/generators/testing/assertions'
require 'generators/fusion_dataset/fusion_dataset_generator'

class FusionDatasetGeneratorTest < Rails::Generators::TestCase
  tests FusionDatasetGenerator
  destination File.expand_path('../tmp', __dir__)

  DUMMY = File.expand_path('../dummy', __dir__)

  setup do
    prepare_destination
    write 'app/models/session/access_token.rb', "class Session::AccessToken < ApplicationRecord\nend\n"
    write 'config/routes.rb', <<~RUBY
      Rails.application.routes.draw do
        mount MissionControl::Jobs::Engine, at: "/jobs"

        AutoController.draw_routes(self)
      end
    RUBY
  end

  # test/dummy runs the request suite against these files. Byte equality keeps the two
  # from drifting: change one and this test names the other.
  test 'the base class and the read are what the dummy app runs' do
    run_generator

    %w[ app/datasets/application_dataset.rb app/models/dataset_read.rb ].each do |path|
      assert_equal File.read(File.join(DUMMY, path)), File.read(File.join(destination_root, path)), path
    end
    assert_file 'test/integration/dataset_reads_test.rb'
  end

  test 'the record of a read outlives its reader' do
    run_generator

    assert_migration 'db/migrate/create_dataset_reads.rb', /t\.references :user, foreign_key: \{ on_delete: :nullify \}/
  end

  test 'the route sits above the ones the auto controllers draw' do
    run_generator

    assert_file 'config/routes.rb' do |routes|
      assert_operator routes.index('mount'), :<, routes.index('resources :datasets, only: :show, param: :name, controller: "fusion_rails/datasets"')
      assert_operator routes.index('resources :datasets'), :<, routes.index('AutoController.draw_routes')
    end
  end

  test 'an app with no companion services is told what to run first' do
    File.delete(File.join(destination_root, 'app/models/session/access_token.rb'))

    # Thor reports a Thor::Error on stderr and stops the run rather than raising it out.
    said = capture(:stderr) { run_generator }

    assert_match(/rails generate fusion_companion_service/, said)
    assert_no_file 'app/datasets/application_dataset.rb'
  end

  test 'an app with a Dataset model of its own keeps its address' do
    write 'app/models/dataset.rb', "class Dataset < ApplicationRecord\nend\n"

    said = capture(:stderr) { run_generator }

    assert_match(%r{/datasets already}, said)
    assert_no_file 'app/datasets/application_dataset.rb'
  end

  test 'a second run changes nothing' do
    run_generator
    routes = File.read(File.join(destination_root, 'config/routes.rb'))

    run_generator ['--force']

    assert_equal routes, File.read(File.join(destination_root, 'config/routes.rb'))
    assert_equal 1, Dir.glob(File.join(destination_root, 'db/migrate/*_create_dataset_reads.rb')).size
  end

  private

  def write(path, content)
    full = File.join(destination_root, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end
end
