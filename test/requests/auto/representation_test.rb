# frozen_string_literal: true

require "dummy_helper"

# The reading the JSON templates and fusion-agent's find tools share.
class Auto::RepresentationTest < ActiveSupport::TestCase
  setup do
    @organization = Organization.create!(name: "Apple Corps")
    @person = @organization.people.create!(first_name: "Ringo", last_name: "Starr", email_address: "ringo@example.com")
  end

  test "attributes are the controller's table columns in order, foreign keys included" do
    representation = Auto::Representation.new(@person)

    assert_equal({ name: "Ringo Starr", email_address: "ringo@example.com", telephone_number: nil, organization_id: @organization.id }, representation.attributes)
  end

  test "references are keyed by the reflection behind a shown foreign key" do
    references = Auto::Representation.new(@person).references

    assert_equal [ :organization ], references.keys.map(&:name)
    assert_equal @organization, references.values.first
    assert_equal "Apple Corps", Auto::Representation.new(@person).display_of(@organization)
  end

  test "a nested controller shapes the record by its own declaration" do
    representation = Auto::Representation.new(@person, controller: Organizations::PeopleController)

    assert_equal Person::KEY_ATTRIBUTES, representation.attributes.keys
  end

  test "a model with no controller falls back to every column but the id" do
    session = @person.organization.then { Session.create!(user: User.create!(email_address: "a@example.com", password: "a-long-enough-password")) }
    attributes = Auto::Representation.new(session).attributes

    assert_not attributes.key?(:id)
    assert_includes attributes.keys, :user_id
    assert_includes attributes.keys, :created_at
  end

  test "collections are what the show page tabs" do
    assert_equal [ :people, :products ], Auto::Representation.new(@organization).collections.map(&:name)
  end

  test "the agent's record shape: a foreign key becomes its reference, in place" do
    representation = Auto::Representation.new(@person)
    references = representation.references
    json = representation.attributes.each_with_object({ id: @person.id, type: "Person" }) do |(attribute, value), hash|
      if (reflection = references.keys.find { |r| r.foreign_key.to_s == attribute.to_s })
        hash[reflection.name] = references[reflection]&.name
      else
        hash[attribute] = value
      end
    end

    assert_equal [ :id, :type, :name, :email_address, :telephone_number, :organization ], json.keys
    assert_equal "Apple Corps", json[:organization]
  end
end
