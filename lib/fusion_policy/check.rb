# frozen_string_literal: true

module FusionPolicy
  # An atom: a named check with a ruby side (evaluated in the record's instance
  # context) and a sql side (evaluated in the class/relation context).
  class Check
    attr_reader :name, :ruby, :sql

    def initialize(name, ruby:, sql:)
      @name = name
      @ruby = ruby
      @sql  = sql
    end
  end
end
