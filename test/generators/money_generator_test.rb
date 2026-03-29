# frozen_string_literal: true

require 'test_helper'
require 'rails/generators'
require 'rails/generators/testing/behavior'
require 'rails/generators/testing/assertions'
require 'generators/money/money_generator'

class MoneyGeneratorTest < Rails::Generators::TestCase
  tests MoneyGenerator
  destination File.expand_path('../tmp', __dir__)

  setup do
    prepare_destination
    FileUtils.mkdir_p(File.join(destination_root, 'app/models'))
    File.write(File.join(destination_root, 'app/models/application_record.rb'), <<~RUBY)
      class ApplicationRecord < ActiveRecord::Base
        primary_abstract_class
      end
    RUBY
  end

  test 'creates initializer' do
    run_generator

    assert_file 'config/initializers/money.rb'
  end

  test 'injects include into application_record' do
    run_generator

    assert_file 'app/models/application_record.rb', /include Monetary/
  end

  test 'is idempotent' do
    run_generator
    run_generator

    content = File.read(File.join(destination_root, 'app/models/application_record.rb'))

    assert_equal 1, content.scan('include Monetary').count
  end
end
