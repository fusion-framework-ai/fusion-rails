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
end
