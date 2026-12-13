class Person < ApplicationRecord
  belongs_to :organization
  belongs_to :manager, class_name: "Person", optional: true
  belongs_to :owner, class_name: "User", optional: true
  has_many :notes, as: :notable, dependent: :destroy

  # The telephone number and the manager are for admins' eyes; everything else a
  # member may do. The manager rule is on the association; it covers manager_id too.
  policy visible_to: :member, creatable_by: :member, editable_by: :member, destroyable_by: :member do
    field(:telephone_number) { visible_to :admin }
    field(:manager) { visible_to :admin }
    field(:title) { visible_to :admin, :owner }
  end

  # Classified, and still shown, taken and searched as before (test/requests/html/field_policy_test.rb).
  classify :telephone_number, as: :personal
  classify :title, as: :internal

  KEY_ATTRIBUTES = [ :name, :email_address, :telephone_number, :organization_id ]

  # Searchable, and read through the organization so a person is found by its name.
  # The manager is picked with a typeahead (test/requests/html/typeahead_field_test.rb).
  has_auto_controller key_attributes: KEY_ATTRIBUTES, includes: [ :organization ], searchable: true, api: :simple,
    typeahead_belongs_to: [ :manager ]

  # The same people as JSON:API documents (test/requests/api/jsonapi_test.rb).
  has_auto_controller controller_name: "ContactsController", key_attributes: KEY_ATTRIBUTES, includes: [ :organization ],
    sidebar: false, api: :jsonapi

  has_nested_auto_controller Organization,
    permit: [ :title, :first_name, :last_name, :email_address, :telephone_number ],
    key_attributes: KEY_ATTRIBUTES,
    api: :simple

  def name
    [ first_name, last_name ].join(" ")
  end
end
