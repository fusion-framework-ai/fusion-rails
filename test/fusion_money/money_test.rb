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
    assert_operator Money.new(200, 'USD'), :>, Money.new(100, 'USD')
    assert_operator Money.new(100, 'USD'), :<, Money.new(200, 'USD')
    assert_equal Money.new(100, 'USD'), Money.new(100, 'USD')
  end

test 'comparing different currencies raises CurrencyMismatchError' do
  assert_raises(Money::CurrencyMismatchError) { Money.new(100, 'USD') <=> Money.new(100, 'GBP') }
  assert_raises(Money::CurrencyMismatchError) { Money.new(100, 'USD') < Money.new(100, 'GBP') }
  assert_raises(Money::CurrencyMismatchError) { [Money.new(100, 'USD'), Money.new(100, 'GBP')].max }
end

test 'different currencies are unequal, and not an error' do
  assert_not_equal Money.new(100, 'USD'), Money.new(100, 'GBP')
  assert_not_equal Money.new(100, 'USD'), 100
end

  test 'to_s formats with symbol' do
    assert_equal '$100', Money.new(100, 'USD').to_s
    assert_equal '£1,234.56', Money.new(1234.56, 'GBP').to_s
    assert_equal '€50,000', Money.new(50_000, 'EUR').to_s
  end

  test 'to_s shows a fractional amount to two places' do
    assert_equal '$12.50', Money.new(12.5, 'USD').to_s
    assert_equal '$8.05', Money.new(8.05, 'USD').to_s
    assert_equal '$12', Money.new(12, 'USD').to_s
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

  test '+ returns Money::Sum' do
    result = Money.new(10, 'USD') + Money.new(5, 'USD')

    assert_instance_of Money::Sum, result
    assert_equal Money.new(15, 'USD'), result
  end

  test "+ nil returns the original" do
    result = Money.new(10, 'USD') + nil
    assert_equal Money.new(10, 'USD'), result
  end

  test '- returns Money::Sum' do
    result = Money.new(10, 'USD') - Money.new(5, 'USD')

    assert_instance_of Money::Sum, result
  end

  test '* returns Money scaled by scalar' do
    result = Money.new(10, 'USD') * 3

    assert_equal Money.new(30, 'USD'), result
    assert_instance_of Money, result
  end

  test '* raises TypeError for non-numeric' do
    assert_raises(TypeError) { Money.new(10, 'USD') * 'foo' }
  end

  test '+ with mixed currencies returns Sum convertible via to_money' do
    result = Money.new(10, 'USD') + Money.new(10, 'GBP')

    assert_instance_of Money::Sum, result
    converted = result.to_money(target_currency: 'USD', rates: { 'GBP' => '1.25' })

    assert_equal Money.new(22.5, 'USD'), converted
  end

  test 'sum adds a list of money' do
    prices = [Money.new(10, 'USD'), Money.new(5, 'USD')]

    assert_equal Money.new(15, 'USD'), prices.sum
    assert_equal Money.new(15, 'USD'), prices.sum(&:itself)
  end

  test 'sum keeps one amount for each currency' do
    total = [Money.new(10, 'USD'), Money.new(5, 'GBP')].sum

    assert_equal({ 'USD' => BigDecimal('10'), 'GBP' => BigDecimal('5') }, total.amounts)
  end

  test 'a number other than zero cannot be added to money' do
    assert_raises(TypeError) { 5 + Money.new(10, 'USD') }
  end

  test '+ raises TypeError for non-Money' do
    assert_raises(TypeError) { Money.new(10, 'USD') + 5 }
  end

  test '- raises TypeError for non-Money' do
    assert_raises(TypeError) { Money.new(10, 'USD') - 5 }
  end
end
