# frozen_string_literal: true

require 'test_helper'

class Money::SumTest < ActiveSupport::TestCase
  test 'same-currency addition equals a Money via ==' do
    sum = Money.new(5, 'USD') + Money.new(5, 'USD')

    assert_equal Money.new(10, 'USD'), sum
  end

  test 'mixed-currency addition stays as Sum' do
    sum = Money.new(10, 'USD') + Money.new(5, 'GBP')

    assert_instance_of Money::Sum, sum
    assert_equal BigDecimal('10'), sum.amounts['USD']
    assert_equal BigDecimal('5'), sum.amounts['GBP']
  end

  test 'subtraction same currency' do
    sum = Money.new(100, 'USD') - Money.new(25, 'USD')

    assert_equal Money.new(75, 'USD'), sum
  end

  test 'subtraction mixed currency' do
    sum = Money.new(10, 'USD') - Money.new(5, 'GBP')

    assert_instance_of Money::Sum, sum
    assert_equal BigDecimal('10'), sum.amounts['USD']
    assert_equal BigDecimal('-5'), sum.amounts['GBP']
  end

  test 'sum + money' do
    sum = Money::Sum.new('USD' => BigDecimal('10'), 'GBP' => BigDecimal('5'))
    result = sum + Money.new(3, 'USD')

    assert_equal BigDecimal('13'), result.amounts['USD']
    assert_equal BigDecimal('5'), result.amounts['GBP']
  end

  test 'sum + sum' do
    a = Money::Sum.new('USD' => BigDecimal('10'))
    b = Money::Sum.new('USD' => BigDecimal('5'), 'GBP' => BigDecimal('3'))
    result = a + b

    assert_equal BigDecimal('15'), result.amounts['USD']
    assert_equal BigDecimal('3'), result.amounts['GBP']
  end

  test 'sum - sum' do
    a = Money::Sum.new('USD' => BigDecimal('10'), 'GBP' => BigDecimal('8'))
    b = Money::Sum.new('USD' => BigDecimal('3'), 'GBP' => BigDecimal('2'))
    result = a - b

    assert_equal BigDecimal('7'), result.amounts['USD']
    assert_equal BigDecimal('6'), result.amounts['GBP']
  end

  test 'to_s with one currency' do
    sum = Money::Sum.new('USD' => BigDecimal('10'))

    assert_equal '$10', sum.to_s
  end

  test 'to_s with two currencies' do
    sum = Money::Sum.new('USD' => BigDecimal('10'), 'GBP' => BigDecimal('5'))

    assert_equal '$10 and £5', sum.to_s
  end

  test 'to_s with three currencies uses Oxford comma' do
    sum = Money::Sum.new('USD' => BigDecimal('10'), 'GBP' => BigDecimal('5'), 'EUR' => BigDecimal('3'))

    assert_equal '$10, £5, and €3', sum.to_s
  end

  test 'to_s with empty amounts' do
    assert_equal '', Money::Sum.new.to_s
  end

  test 'to_money single currency' do
    sum = Money::Sum.new('USD' => BigDecimal('42'))

    assert_equal Money.new(42, 'USD'), sum.to_money
  end

  test 'to_money raises CurrencyMismatchError for multi-currency' do
    sum = Money::Sum.new('USD' => BigDecimal('10'), 'GBP' => BigDecimal('5'))
    assert_raises(Money::CurrencyMismatchError) { sum.to_money }
  end

  test 'to_money with target and rates converts currencies' do
    sum = Money::Sum.new('USD' => BigDecimal('10'), 'GBP' => BigDecimal('5'))
    result = sum.to_money(target_currency: 'USD', rates: { 'GBP' => '1.25' })

    assert_equal Money.new(BigDecimal('16.25'), 'USD'), result
  end

  test 'to_money with target and rates raises for missing rate' do
    sum = Money::Sum.new('USD' => BigDecimal('10'), 'GBP' => BigDecimal('5'))
    assert_raises(ArgumentError) { sum.to_money(target_currency: 'USD', rates: {}) }
  end

  test 'money == sum (via Money#<=>)' do
    sum = Money.new(5, 'USD') + Money.new(5, 'USD')

    assert_equal Money.new(10, 'USD'), sum
    assert_equal sum, Money.new(10, 'USD')
  end

  test 'multi-currency sum does not equal Money' do
    sum = Money.new(10, 'USD') + Money.new(5, 'GBP')

    refute_equal Money.new(10, 'USD'), sum
  end

test 'comparing a multi-currency sum raises CurrencyMismatchError' do
  sum = Money.new(10, 'USD') + Money.new(5, 'GBP')

  assert_raises(Money::CurrencyMismatchError) { sum > Money.new(1, 'USD') }
  assert_raises(Money::CurrencyMismatchError) { Money.new(1, 'USD') > sum }
end

  test 'zeroed-out currencies are stripped' do
    sum = Money.new(5, 'USD') + Money.new(5, 'GBP') - Money.new(5, 'GBP')

    assert_equal Money.new(5, 'USD'), sum
    assert_equal({ 'USD' => BigDecimal('5') }, sum.amounts)
  end

  test 'sum adds a list of sums' do
    sums = [Money.new(10, 'USD') + Money.new(5, 'GBP'), Money.new(1, 'USD') + Money.new(1, 'GBP')]

    assert_equal({ 'USD' => BigDecimal('11'), 'GBP' => BigDecimal('6') }, sums.sum.amounts)
  end

  test 'a number other than zero cannot be added to a sum' do
    assert_raises(TypeError) { 5 + Money::Sum.new('USD' => BigDecimal('10')) }
  end

  test '+ raises TypeError for non-Money/Sum' do
    sum = Money::Sum.new('USD' => BigDecimal('10'))
    assert_raises(TypeError) { sum + 5 }
  end

  test '- raises TypeError for non-Money/Sum' do
    sum = Money::Sum.new('USD' => BigDecimal('10'))
    assert_raises(TypeError) { sum - 'foo' }
  end

  test 'inspect' do
    sum = Money::Sum.new('USD' => BigDecimal('10'))

    assert_equal '#<Money::Sum {USD: $10}>', sum.inspect
  end
end
