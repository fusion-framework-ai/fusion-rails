# frozen_string_literal: true

require 'test_helper'
require 'active_record'
require 'rails/generators'
require 'rails/generators/testing/behavior'
require 'rails/generators/testing/assertions'
require 'rails/generators/active_record/model/model_generator'
require 'rails/generators/test_unit/model/model_generator'
require 'fusion_money/generated_attribute'

Rails::Generators::GeneratedAttribute.singleton_class.prepend(FusionMoney::GeneratedAttribute)
Rails::Generators::GeneratedAttribute.prepend(FusionMoney::MoneyAttribute)
FusionMoney::ModelGenerator.install(ActiveRecord::Generators::ModelGenerator)
FusionMoney::Fixture.install(TestUnit::Generators::ModelGenerator)

# What `price:money` gives a generated model: the column pair in the migration, and
# `money :price` in the model, so nothing is left to write by hand.
class MoneyAttributeTest < Rails::Generators::TestCase
  tests ActiveRecord::Generators::ModelGenerator
  destination File.expand_path('../tmp', __dir__)

  setup { prepare_destination }

  test 'price:money writes the column pair and the declaration' do
    run_generator %w[LineItem description:string price:money tax:money_with_currency --migration --skip-test-framework]

    assert_migration 'db/migrate/create_line_items.rb' do |migration|
      assert_match(/t\.money_with_currency :price/, migration)
      assert_match(/t\.money_with_currency :tax/, migration)
      assert_no_match(/t\.money :price/, migration)
    end
    assert_file 'app/models/line_item.rb', /^  money :price, :tax$/
  end

  test 'a model with no money attribute is left as Rails writes it' do
    run_generator %w[Bulletin body:text --migration --skip-test-framework]

    assert_file 'app/models/bulletin.rb' do |model|
      assert_no_match(/money/, model)
    end
  end
end

# The fixture names the two columns, with a value, so the generated tests load it.
class MoneyAttributeFixtureTest < Rails::Generators::TestCase
  tests TestUnit::Generators::ModelGenerator
  destination File.expand_path('../tmp', __dir__)

  setup { prepare_destination }

  test 'price:money writes the column pair into the fixture' do
    run_generator %w[LineItem invoice:references description:string price:money --fixture]

    assert_file 'test/fixtures/line_items.yml' do |fixture|
      assert_equal(
        { 'invoice' => 'one', 'description' => 'MyString', 'price_amount' => 9.99, 'price_currency' => 'USD' },
        YAML.safe_load(fixture)['one']
      )
    end
  end
end
