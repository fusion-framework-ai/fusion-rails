# frozen_string_literal: true

module FusionPolicy
  # An atom: a named check with a ruby side (evaluated in the record's instance
  # context) and a sql side (evaluated in the class/relation context). A check is
  # asked about a missing user only if it is `anonymous`; otherwise no user fails it.
  class Check
    attr_reader :name, :ruby, :sql

    def initialize(name, ruby:, sql:, anonymous: false)
      @name = name
      @ruby = ruby
      @sql = sql
      @anonymous = anonymous
    end

    def anonymous? = @anonymous
  end
end
