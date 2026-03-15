# frozen_string_literal: true

require 'test_helper'

class MoneyTest < ActiveSupport::TestCase
  test 'initializes with amount and currency' do
    money = Money.new(100, 'USD')
    assert_equal BigDecimal('100'), money.amount
    assert_equal 'USD', money.currency
  end

  test 'defaults to default_currency' do
    money = Money.new(100)
    assert_equal Money.default_currency, money.currency
  end

  test 'comparable with same currency' do
    assert Money.new(200, 'USD') > Money.new(100, 'USD')
    assert Money.new(100, 'USD') < Money.new(200, 'USD')
    assert Money.new(100, 'USD') == Money.new(100, 'USD') # rubocop:disable Lint/BinaryOperatorWithIdenticalOperands
  end

  test 'not comparable with different currencies' do
    assert_nil Money.new(100, 'USD') <=> Money.new(100, 'GBP')
  end

  test 'to_s formats with symbol' do
    assert_equal '$100', Money.new(100, 'USD').to_s
    assert_equal '£1,234.56', Money.new(1234.56, 'GBP').to_s
    assert_equal '€50,000', Money.new(50_000, 'EUR').to_s
  end

  test 'to_s with unknown currency uses code prefix' do
    assert_equal 'CHF 100', Money.new(100, 'CHF').to_s
  end

  test 'to_s formats negative amounts' do
    assert_equal '−$100', Money.new(-100, 'USD').to_s
    assert_equal '−£1,234.56', Money.new(-1234.56, 'GBP').to_s
  end

  test 'to_s returns empty string for nil amount' do
    assert_equal '', Money.new(nil).to_s
  end

  test 'parse delegates to Parser' do
    assert_equal Money.new(100, 'USD'), Money.parse('$100')
  end

  test 'eql? and hash' do
    a = Money.new(100, 'USD')
    b = Money.new(100, 'USD')
    assert a.eql?(b)
    assert_equal a.hash, b.hash

    set = Set.new([a, b])
    assert_equal 1, set.size
  end

  test 'inspect' do
    assert_equal '#<Money $100>', Money.new(100, 'USD').inspect
  end
end
