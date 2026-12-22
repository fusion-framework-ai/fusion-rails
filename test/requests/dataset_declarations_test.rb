# frozen_string_literal: true

require "dummy_helper"

# What stops an application whose dataset would give away what it keeps in.
class DatasetDeclarationsTest < ActiveSupport::TestCase
  test "the dummy's own datasets are allowed, and ApplicationDataset is not one" do
    [ PeopleDataset, ProductsDataset, NotesDataset, ApplicationDataset ].each(&:verify!)

    assert_equal PeopleDataset, FusionRails::Dataset.find_by_name("people")
    assert_nil FusionRails::Dataset.find_by_name("application")
  end

  test "a model with no policy is refused" do
    assert_refused(/Secret, which has no policy/) { records Secret; columns :id }
  end

  test "a sensitive column is refused" do
    assert_refused(/telephone_number, which is marked as sensitive/) { records Person; columns :id, :telephone_number }
  end

  test "a column that filter_parameters keeps out of the logs is refused, an email address among them" do
    assert_refused(/email_address, which filter_parameters/) { records Person; columns :email_address }
    assert_refused(/password_digest, which filter_parameters/) { records User; columns :password_digest }
  end

  test "an encrypted column is refused" do
    assert_refused(/title, which is encrypted/) { records PersonWithEncryptedTitle; columns :title }
  end

  test "what only a subclass keeps in is refused" do
    assert_refused(/telephone_number, which is marked as sensitive/) { records PersonWithEncryptedTitle; columns :telephone_number }
  end

  test "an alias of a column that is kept in is refused" do
    assert_refused(/phone, which is marked as sensitive/) { records PersonWithAliases; columns :phone }
    assert_refused(/contact, which filter_parameters/) { records PersonWithAliases; columns :contact }
  end

  test "an association is refused, because it would bring every attribute of its record" do
    assert_refused(/organization, which is an association/) { records Person; columns :organization }
  end

  test "a dataset that declares half of itself is refused" do
    assert_refused(/declares no records or no columns/) { records Person }
    assert_refused(/declares no records or no columns/) { columns :id }
  end

  test "the application runs the check as it starts" do
    leaky = dataset { records Person; columns :telephone_number }

    error = assert_raises(ArgumentError) { Rails.application.reloader.prepare! }
    assert_match leaky.name, error.message
  end

  test "the check reads no table, so an image builds without a database" do
    declared = dataset { records Person, -> { where(title: "Drummer") }; columns :id, :title }

    assert_no_queries { declared.verify! }
  end

  class PersonWithEncryptedTitle < ApplicationRecord
    self.table_name = "people"
    policy visible_to: :member
    encrypts :title
  end

  class PersonWithAliases < ApplicationRecord
    self.table_name = "people"
    policy visible_to: :member
    mark_as_sensitive :telephone_number
    alias_attribute :phone, :telephone_number
    alias_attribute :contact, :email_address
  end

  class SubclassWithSensitiveNumber < PersonWithEncryptedTitle
    mark_as_sensitive :telephone_number
  end

  private
    def dataset(&declaration)
      Class.new(ApplicationDataset) do
        def self.name = "UndertestDataset"
        class_eval(&declaration)
      end
    end

    def assert_refused(message, &declaration)
      error = assert_raises(ArgumentError) { dataset(&declaration).verify! }
      assert_match message, error.message
    end
end
