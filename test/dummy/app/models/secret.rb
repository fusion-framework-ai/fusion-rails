# No policy: the resource that proves a model without one is refused everywhere.
class Secret < ApplicationRecord
  has_auto_controller searchable: true
end
