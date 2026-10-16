# Columns that hold secrets, and no permit: — the resource that proves the auto views
# neither show nor accept them (test/requests/html/secret_columns_test.rb).
class ApiClient < ApplicationRecord
  policy everything: :anyone

  has_auto_controller sidebar: false, searchable: true, api: :simple
end
