# frozen_string_literal: true

require 'test_helper'

class MoneyColumnTest < ActiveSupport::TestCase
  test 'money_with_currency defines decimal and string columns' do
    columns = []

    table_definition = Class.new do
      include FusionMoney::MoneyColumn

      define_method(:decimal) { |name, **opts| columns << [:decimal, name, opts] }
      define_method(:string) { |name, **opts| columns << [:string, name, opts] }
    end.new

    table_definition.money_with_currency(:price)

    assert_equal :decimal, columns[0][0]
    assert_equal :price_amount, columns[0][1]
    assert_equal({ precision: 10, scale: 2 }, columns[0][2])

    assert_equal :string, columns[1][0]
    assert_equal :price_currency, columns[1][1]
    assert_equal({}, columns[1][2])
  end

  test 'money_with_currency passes custom precision and scale' do
    columns = []

    table_definition = Class.new do
      include FusionMoney::MoneyColumn

      define_method(:decimal) { |name, **opts| columns << [:decimal, name, opts] }
      define_method(:string) { |name, **opts| columns << [:string, name, opts] }
    end.new

    table_definition.money_with_currency(:price, precision: 15, scale: 4)

    assert_equal({ precision: 15, scale: 4 }, columns[0][2])
  end
end
