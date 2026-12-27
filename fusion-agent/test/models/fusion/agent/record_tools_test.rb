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

  test "a find tool matches the columns of a record the index shows beside each row, as the index's search does" do
    desk = Workspace::Desk.new(name: "Desk")
    drummer = Person.create!(name: "The drummer", user: User.create!(email_address: "ringo@apple.example"))

    assert_empty desk.find_people(query: "apple")
    assert_empty desk.find_anything(query: "apple")

    with_index_of Person, including: [ :user ] do
      assert_equal [ drummer.id ], desk.find_people(query: "apple").map { |json| json[:id] }
      assert_equal [ drummer.id ], desk.find_anything(query: "apple").map { |json| json[:id] }
      assert_equal [ drummer.id ], desk.find_people(query: "drummer").map { |json| json[:id] }
    end
  end

  # The harness's users have no roles, so the policy's checks read the role the vault is given.
  FusionPolicy.define_check :vault_reader, ruby: ->(user) { true }, sql: ->(user) { all }
  FusionPolicy.define_check :vault_manager, ruby: ->(user) { user.role == :manager }, sql: ->(user) { user.role == :manager ? all : none }

  class Workspace::Vault < ApplicationRecord
    self.table_name = "workspaces"
    include Fusion::Agent::Engagable

    class Member < ApplicationRecord
      self.table_name = "people"

      policy do
        visible_to :vault_reader
        field(:name) { visible_to :vault_manager }
      end
    end

    Reader = Struct.new(:role)

    provides_agent_tool_crud_access_to :members, scope: -> { Member.all }

    attribute :reader_role
    def user = Reader.new(reader_role)
  end

  test "a find tool does not match a column a field policy withholds from the engager's user" do
    member = Workspace::Vault::Member.create!(name: "Zaphod Beeblebrox")

    assert_equal [ member.id ], Workspace::Vault.new(reader_role: :manager).find_members(query: "zaphod").map { |json| json[:id] }
    assert_equal [ member.id ], Workspace::Vault.new(reader_role: :manager).find_anything(query: "zaphod").map { |json| json[:id] }
    assert_empty Workspace::Vault.new(reader_role: :reader).find_members(query: "zaphod")
    assert_empty Workspace::Vault.new(reader_role: :reader).find_anything(query: "zaphod")
  end

  FusionPolicy.define_check :vault_filed, ruby: ->(user) { name.start_with?("Filed") }, sql: ->(user) { where("people.name LIKE 'Filed%'") }

  # A record whose children each have a policy of their own, or none.
  class Workspace::Vault::Shelf < ApplicationRecord
    self.table_name = "users"
    policy visible_to: :vault_reader

    class Paper < ApplicationRecord
      self.table_name = "people"
      policy visible_to: [ :vault_filed, :vault_manager ]
    end

    class Key < ApplicationRecord
      self.table_name = "people"
      policy visible_to: :vault_manager
    end

    class Stray < ApplicationRecord
      self.table_name = "people"
    end

    has_many :papers, class_name: "Workspace::Vault::Shelf::Paper", foreign_key: :user_id
    has_many :keys, class_name: "Workspace::Vault::Shelf::Key", foreign_key: :user_id
    has_many :strays, class_name: "Workspace::Vault::Shelf::Stray", foreign_key: :user_id

    def name = email_address
  end

  class Workspace::Vault
    provides_agent_tool_crud_access_to :shelves, scope: -> { Shelf.all }, class_name: "Workspace::Vault::Shelf", only: %i[ index show ]
  end

  test "a show tool lists and counts the children their own policy shows the engager's user" do
    shelf = Workspace::Vault::Shelf.create!(email_address: "shelf@apple.example")
    shelf.papers.create!(name: "Filed deed")
    shelf.papers.create!(name: "Loose will")

    related = Workspace::Vault.new(reader_role: :reader).show_shelf(id: shelf.id)[:related]
    assert_equal [ :papers ], related.keys
    assert_equal 1, related[:papers][:count]
    assert_equal 1, related[:papers][:records].size
    assert_match "Filed deed", related[:papers][:records].first

    related = Workspace::Vault.new(reader_role: :manager).show_shelf(id: shelf.id)[:related]
    assert_equal [ :papers, :keys ], related.keys
    assert_equal 2, related[:papers][:count]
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
    belongs_to :user_workspace, class_name: "Workspace", foreign_key: :user_id, optional: true
    accepts_nested_attributes_for :user
    accepts_nested_attributes_for :owner, update_only: true
    accepts_nested_attributes_for :user_workspace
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

  test "nested attributes named as strings are offered as those named as symbols are" do
    fields = Fusion::Agent::Conversational.nested_form_fields(Membership, [ { user_attributes: %w[ email_address ] } ])

    assert_equal %i[ user_email_address ], fields.map(&:param)
    assert_equal :email_address, fields.sole.attribute
  end

  test "a hash in permit: that names no nested child is not offered" do
    permits = [ { user: [ :email_address ] }, { workspace_attributes: [ :name ] } ]

    assert_empty Fusion::Agent::Conversational.nested_form_fields(Membership, permits),
      "user is an association, but only user_attributes writes it, and nothing accepts nested attributes for a workspace"
  end

  test "two nested fields with one flat name are both left out" do
    permits = [ { user_attributes: [ :workspace_name, :email_address ] }, { user_workspace_attributes: [ :name ] } ]

    assert_equal %i[ user_email_address ], Fusion::Agent::Conversational.nested_form_fields(Membership, permits).map(&:param)
  end

  test "a nested field that permit: names twice is offered once" do
    permits = [ { user_attributes: [ :email_address ] }, { user_attributes: [ :email_address ] } ]

    assert_equal %i[ user_email_address ], Fusion::Agent::Conversational.nested_form_fields(Membership, permits).map(&:param)
  end

  test "the nested fields join the tool's params, and reach the form under the child's key" do
    form = form_contract(permitting: [ :name ], nested: [ { user_attributes: [ :email_address ] } ])
    specs = Fusion::Agent::Conversational.form_param_specs_for(Membership, "memberships", controller: form)
    params = Fusion::Agent::Conversational.form_params_for(Membership,
      { name: "Ringo Starr", user_email_address: "ringo@example.com" }, controller: form)

    assert_equal %i[ name user_email_address ], specs.keys
    assert_equal "The membership's user email address", specs[:user_email_address][:desc]
    assert_equal({ name: "Ringo Starr", user_attributes: { email_address: "ringo@example.com" } }, params)
  end

  test "Fusion's own form renders no nested fields, so none are offered for it" do
    form = form_contract(permitting: [ :name ], nested: [ { user_attributes: [ :email_address ] } ], form_replaced: false)
    params = Fusion::Agent::Conversational.form_params_for(Membership, { name: "Ringo Starr" }, controller: form)

    assert_equal %i[ name ], Fusion::Agent::Conversational.form_param_specs_for(Membership, "memberships", controller: form).keys
    assert_equal({ name: "Ringo Starr" }, params)
  end

  test "an attribute of the resource's own keeps a name it shares with a nested field" do
    form = form_contract(permitting: [ :user_email_address ], nested: [ { user_attributes: [ :email_address ] } ])
    params = Fusion::Agent::Conversational.form_params_for(Membership, { user_email_address: "ringo@example.com" }, controller: form)

    assert_equal({ user_email_address: "ringo@example.com" }, params)
  end

  test "a child chosen by its id takes no nested fields" do
    form = form_contract(permitting: [ :name, :user_id ], nested: [ { user_attributes: [ :email_address ] } ])
    specs = Fusion::Agent::Conversational.form_param_specs_for(Membership, "memberships", controller: form)
    chosen = Fusion::Agent::Conversational.form_params_for(Membership,
      { user_id: 7, user_email_address: "ringo@example.com" }, controller: form)
    described = Fusion::Agent::Conversational.form_params_for(Membership,
      { user_email_address: "ringo@example.com" }, controller: form)

    assert_equal "The membership's user email address. Ignored when user_id is passed", specs[:user_email_address][:desc]
    assert_equal({ user_id: 7 }, chosen)
    assert_equal({ user_attributes: { email_address: "ringo@example.com" } }, described)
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
    # The harness has no auto controllers, so this stands in for the model's index:
    # the records it loads beside each row, and the columns of its table.
    Index = Struct.new(:model, :includes) do
      def table_attributes = model.column_names - %w[ id ]
    end

    def with_index_of(model, including:)
      lookup = AutoController.method(:controller_for_model)
      AutoController.define_singleton_method(:controller_for_model) { |asked| Index.new(model, including) if asked == model }
      yield
    ensure
      AutoController.define_singleton_method(:controller_for_model, lookup)
    end

    # The harness has no auto controllers, so this stands in for the model's own:
    # all the proposal tools read of it is what its form permits and whose form it is.
    FormContract = Struct.new(:permitted_attributes, :nested_attributes, :form_replaced) do
      def form_replaced?(_action) = form_replaced
    end

    def form_contract(permitting:, nested:, form_replaced: true)
      FormContract.new(permitting, nested, form_replaced)
    end
end
