# frozen_string_literal: true

require "dummy_helper"

# Current.user is the default viewer: a guarded field is guarded on every read in a
# request, with nobody calling viewed_by. Outside a request there is no Current.user
# and the field reads; an explicit viewer overrides; a validation sees the data.
class DefaultViewerTest < ActiveSupport::TestCase
  # A person whose telephone number must be present — and is admin-only to read.
  class GuardedPerson < Person
    validates :telephone_number, presence: true
  end

  setup do
    @organization = Organization.create!(name: "Apple Corps")
    @person = Person.create!(first_name: "Ringo", last_name: "Starr", telephone_number: "0151 496 0000", organization: @organization)
    @member = User.create!(email_address: "member@example.com", password: "a-long-enough-password")
    @admin = User.create!(email_address: "admin@example.com", password: "a-long-enough-password", role: :admin)
  end

  test "the signed-in person is the viewer without anyone saying so" do
    Current.set(user: @member) { assert_instance_of FusionPolicy::ForbiddenField, @person.telephone_number }
    Current.set(user: @admin) { assert_equal "0151 496 0000", @person.telephone_number }
  end

  test "with nobody signed in the field reads" do
    Current.set(user: nil) { assert_equal "0151 496 0000", @person.telephone_number }
  end

  test "an explicit viewer overrides the signed-in person" do
    Current.set(user: @admin) { assert_instance_of FusionPolicy::ForbiddenField, @person.viewed_by(@member).telephone_number }
  end

  test "a validation on a guarded field sees the data, so a member who may not read it can still save" do
    guarded = Current.set(user: @admin) { GuardedPerson.create!(first_name: "George", last_name: "Harrison", telephone_number: "0151 496 0001", organization: @organization) }

    Current.set(user: @member) do
      guarded.first_name = "Geo"
      assert guarded.save, guarded.errors.full_messages.join(", ")
    end
    assert_equal "Geo", guarded.reload.first_name
  end
end
