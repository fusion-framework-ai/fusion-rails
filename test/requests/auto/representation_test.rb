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

  # The agent reads records in jobs, where Current is unset; it names the viewer
  # itself, and a field policy holds for that viewer as it does on the page.
  test "a named viewer is held to the field policy without Current" do
    @person.update!(telephone_number: "0151 496 0000")
    member = User.create!(email_address: "member@example.com", password: "a-long-enough-password")
    admin = User.create!(email_address: "admin@example.com", password: "a-long-enough-password", role: :admin)

    assert_instance_of FusionPolicy::ForbiddenField, Auto::Representation.new(@person, viewer: member).attributes[:telephone_number]
    assert_equal "0151 496 0000", Auto::Representation.new(@person, viewer: admin).attributes[:telephone_number]
  end

  test "a withheld association reads as absent, and so does its key" do
    boss = @organization.people.create!(first_name: "Brian", last_name: "Epstein")
    @person.update!(manager: boss)
    member = User.create!(email_address: "member@example.com", password: "a-long-enough-password")

    representation = Auto::Representation.new(@person, controller: nil, viewer: member)
    assert_instance_of FusionPolicy::ForbiddenField, representation.attributes[:manager_id]
    assert_nil representation.references.find { |reflection, _| reflection.name == :manager }.last
    assert_equal @organization, representation.references.find { |reflection, _| reflection.name == :organization }.last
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
    assert_equal [ :people, :products, :payments, :contracts, :loans, :notes ], Auto::Representation.new(@organization).collections.map(&:name)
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
