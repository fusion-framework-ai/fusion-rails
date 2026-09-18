# frozen_string_literal: true

require "dummy_helper"

# Global search: one group per searchable resource that matches, capped per group,
# ignoring a query too short to mean anything, and scoped the way the index is.
class Auto::GlobalSearchTest < ActiveSupport::TestCase
  setup do
    @apple = Organization.create!(name: "Apple Corps")
    @ringo = @apple.people.create!(first_name: "Ringo", last_name: "Starr")
    @member = User.create!(email_address: "member@example.com", password: "a-long-enough-password")
  end

  # Global search is scoped by each resource's policy, as the index is, so it runs
  # as somebody.
  def run_as(user, *args, **opts)
    Current.set(user: user) { Auto::Search.run(*args, **opts) }
  end

  test "a query shorter than two characters finds nothing" do
    assert_empty run_as(@member, "a")
    assert_empty run_as(@member, " ")
  end

  test "one group per resource that matches, people found through their organization" do
    groups = run_as(@member, "apple")

    assert_equal %w[organizations people], groups.map(&:name).map(&:to_s).sort
    assert_equal [ @apple ], groups.find { |g| g.name.to_s == "organizations" }.records
    assert_equal [ @ringo ], groups.find { |g| g.name.to_s == "people" }.records
  end

  test "a resource with no match has no group" do
    groups = run_as(@member, "ringo")
    assert_equal [ "people" ], groups.map(&:name).map(&:to_s)
  end

  # A resource's policy scopes the global search as it scopes the index: a member
  # finds no product they may not see, an admin finds it.
  test "a resource's visibility rule holds" do
    @apple.products.create!(name: "Abbey Road", status: "active")
    admin = User.create!(email_address: "admin@example.com", password: "a-long-enough-password", role: :admin)

    assert_empty run_as(@member, "abbey")
    assert_equal [ "products" ], run_as(admin, "abbey").map(&:name).map(&:to_s)
  end

  test "each group is capped" do
    7.times { |i| Organization.create!(name: "Beat #{i}") }
    group = run_as(@member, "beat", per_group: 5).find { |g| g.name.to_s == "organizations" }
    assert_equal 5, group.records.size
  end
end
