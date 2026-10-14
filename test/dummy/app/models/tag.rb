# No api: — the resource that proves a JSON request is refused.
class Tag < ApplicationRecord
  policy everything: :anyone
  has_auto_controller
end
