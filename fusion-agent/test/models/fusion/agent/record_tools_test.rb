require "test_helper"

# The record tools any engager grants its agents: find and show over the resources
# it names, with no conversation. The proposal tools put a form in a conversation,
# so only a conversational engager grants them.
class Fusion::Agent::RecordToolsTest < ActiveSupport::TestCase
  class Workspace::Desk < ApplicationRecord
    self.table_name = "workspaces"
    include Fusion::Agent::Engagable

    provides_agent_tool_crud_access_to :people, scope: -> { Person.all }

    def user = nil
  end

  test "an engager that is not conversational grants find and show" do
    desk = Workspace::Desk.new(name: "Desk")
    person = Person.create!(name: "Ringo Starr")

    assert_equal [ "people" ], Workspace::Desk.agent_tool_find_scopes.keys
    assert_includes desk.find_people(query: "ringo").map { |json| json[:id] }, person.id
    assert_equal "Ringo Starr", desk.show_person(id: person.id)[:name]
    assert_equal Fusion::Agent.record_reference.call(person), desk.show_person(id: person.id)[:reference],
      "a found record carries the words to name it by, so the model never composes them"
    assert_respond_to desk, :find_anything
    assert_not_respond_to desk, :new_person
    assert_not_respond_to desk, :edit_person
  end

  test "the proposal tools need a conversation" do
    error = assert_raises(ArgumentError) do
      Class.new(ApplicationRecord) do
        self.table_name = "workspaces"
        include Fusion::Agent::Engagable
        def self.name = "Bench"
        provides_agent_tool_crud_access_to :people, only: [ :index, :new ]
      end
    end
    assert_match(/include Fusion::Agent::Conversational/, error.message)
  end

  class Workspace::Chair < ApplicationRecord
    self.table_name = "workspaces"
    include Fusion::Agent::Conversational
    converses_with ChatAgent

    provides_agent_tool_crud_access_to :people, scope: -> { Person.all }

    def user = nil
  end

  test "a conversational engager grants all four" do
    chair = Workspace::Chair.new(name: "Chair")

    assert_respond_to chair, :find_people
    assert_respond_to chair, :show_person
    assert_respond_to chair, :new_person
    assert_respond_to chair, :edit_person
    assert_same Fusion::Agent::Engagable.provided_tool_specs, Fusion::Agent::Conversational.provided_tool_specs
  end

  test "only a proposal tool's result tells the agent to announce a form" do
    chair = Workspace::Chair.create!(name: "Chair")
    chair.start_conversation!
    ringo = Person.create!(name: "Ringo Starr")

    created = chair.new_person(name: "Paul McCartney")
    changed = chair.edit_person(id: ringo.id, name: "Richard Starkey")

    assert_equal 2, chair.conversation.change_proposals.count
    [ created, changed ].each do |result|
      assert_match(/form is below the conversation/, result[:next])
    end
  end

  # A form that writes a child through accepts_nested_attributes_for, as a request's
  # form writes the contact it names.
  class Membership < ApplicationRecord
    self.table_name = "people"
    belongs_to :user, optional: true
    belongs_to :owner, class_name: "User", foreign_key: :user_id, optional: true
    accepts_nested_attributes_for :user
    accepts_nested_attributes_for :owner, update_only: true
  end

  class Team < ApplicationRecord
    self.table_name = "users"
    has_many :members, class_name: "Person", foreign_key: :user_id
    accepts_nested_attributes_for :members
  end

  test "a proposal tool offers the fields of a single nested child under flat names" do
    fields = Fusion::Agent::Conversational.nested_form_fields(Membership,
      [ { user_attributes: [ :id, :email_address, :workspace_id, :_destroy ] } ])

    assert_equal %i[ user_email_address user_workspace_id ], fields.map(&:param)
    assert_equal [ :user_attributes ], fields.map(&:nested_key).uniq
    assert_equal User, fields.first.association.klass
  end

  test "a list of children is not offered, since flat params cannot hold one" do
    assert_empty Fusion::Agent::Conversational.nested_form_fields(Team, [ { members_attributes: [ :name ] } ])
  end

  test "a change offers only a child its parent updates in place" do
    permits = [ { user_attributes: [ :email_address ] }, { owner_attributes: [ :email_address ] } ]

    assert_equal %i[ owner_email_address ],
      Fusion::Agent::Conversational.nested_form_fields(Membership, permits, changing: true).map(&:param)
    assert_equal %i[ user_email_address owner_email_address ],
      Fusion::Agent::Conversational.nested_form_fields(Membership, permits).map(&:param)
  end

  test "the nested fields join the tool's params, and reach the form under the child's key" do
    with_auto_controller permitting: [ :name ], nested: [ { user_attributes: [ :email_address ] } ] do
      specs = Fusion::Agent::Conversational.form_param_specs_for(Membership, "memberships")
      params = Fusion::Agent::Conversational.form_params_for(Membership,
        { name: "Ringo Starr", user_email_address: "ringo@example.com" })

      assert_equal %i[ name user_email_address ], specs.keys
      assert_equal "The membership's user email address", specs[:user_email_address][:desc]
      assert_equal({ name: "Ringo Starr", user_attributes: { email_address: "ringo@example.com" } }, params)
    end
  end

  test "an attribute of the resource's own keeps a name it shares with a nested field" do
    with_auto_controller permitting: [ :user_email_address ], nested: [ { user_attributes: [ :email_address ] } ] do
      params = Fusion::Agent::Conversational.form_params_for(Membership, { user_email_address: "ringo@example.com" })

      assert_equal({ user_email_address: "ringo@example.com" }, params)
    end
  end

  # A model defined inside the engager, as Invoice::LineItem is inside Invoice.
  class Roster < ApplicationRecord
    self.table_name = "workspaces"
    include Fusion::Agent::Engagable

    class Member < ApplicationRecord
      self.table_name = "people"
      belongs_to :user, optional: true
    end

    provides_agent_tool_crud_access_to :members
    provides_agent_tool_crud_access_to :contacts, class_name: "Person"

    def user = nil
  end

  test "a resource name finds the model inside the engager, as has_many does" do
    member = Roster::Member.create!(name: "Jane Doe")

    assert_equal Roster::Member, Roster.agent_tool_model("members")
    assert_includes Roster.new(name: "Roster").find_members(query: "jane").map { |json| json[:id] }, member.id
  end

  test "class_name: names the model outright" do
    person = Person.create!(name: "John Doe")

    assert_equal Person, Roster.agent_tool_model("contacts")
    assert_equal "John Doe", Roster.new(name: "Roster").show_contact(id: person.id)[:name]
  end

  test "class_name: goes with one resource" do
    error = assert_raises(ArgumentError) do
      Class.new(ApplicationRecord) do
        self.table_name = "workspaces"
        include Fusion::Agent::Engagable
        def self.name = "Bench"
        provides_agent_tool_crud_access_to :people, :contacts, class_name: "Person"
      end
    end
    assert_match(/class_name: names one model/, error.message)
  end

  private
    # The harness has no auto controllers, so one stands in for the model's own:
    # all the proposal tools read of it is what its form permits.
    def with_auto_controller(permitting:, nested:)
      lookup = AutoController.method(:controller_for_model)
      controller = Struct.new(:permitted_attributes, :nested_attributes).new(permitting, nested)
      AutoController.singleton_class.silence_redefinition_of_method(:controller_for_model)
      AutoController.define_singleton_method(:controller_for_model) { |_model| controller }
      yield
    ensure
      AutoController.singleton_class.silence_redefinition_of_method(:controller_for_model)
      AutoController.define_singleton_method(:controller_for_model, lookup)
    end
end
