# No api: — the resource that proves a JSON request is refused.
class Tag < ApplicationRecord
  policy everything: :anyone
  has_auto_controller
  # A form whose History group has nothing to edit (test/requests/html/field_groups_test.rb).
  has_auto_controller controller_name: "LabelsController", name: "Label", sidebar: false,
    permit: [ :name ], field_groups: { label: [ :name ], history: [ :created_at, :updated_at ] }
end
