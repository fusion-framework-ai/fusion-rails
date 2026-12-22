# One read of a dataset by a companion service, recorded before its first record leaves. It
# has no count when the read stopped early.
class DatasetRead < ApplicationRecord
  skip_change_tracking

  belongs_to :user, optional: true

  policy visible_to: :admin

  has_auto_controller only: %i[ index show ],
    key_attributes: [ :dataset_name, :user_id, :companion_service_name, :report, :records_count, :created_at ],
    sidebar: { icon: "table-cells", group: "Admin" }

  alias_attribute :name, :dataset_name
end
