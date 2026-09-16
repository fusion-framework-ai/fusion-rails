class Person < ApplicationRecord
  belongs_to :organization

  KEY_ATTRIBUTES = [ :name, :email_address, :telephone_number, :organization_id ]

  has_auto_controller key_attributes: KEY_ATTRIBUTES, api: :simple

  has_nested_auto_controller Organization,
    permit: [ :title, :first_name, :last_name, :email_address, :telephone_number ],
    key_attributes: KEY_ATTRIBUTES,
    api: :simple

  def name
    [ first_name, last_name ].join(" ")
  end
end
