# Plain columns throughout, so the schema loads before any extension is consulted.
ActiveRecord::Schema[8.1].define do
  create_table :users, force: true do |t|
    t.string :email_address, null: false
    t.string :password_digest, null: false
    t.string :role, null: false, default: "member"
    t.string :first_name
    t.string :last_name
    t.timestamps
  end
  add_index :users, :email_address, unique: true

  create_table :sessions, force: true do |t|
    t.references :user, null: false
    t.string :ip_address
    t.string :user_agent
    t.timestamps
  end

  create_table :session_access_tokens, force: true do |t|
    t.references :session, null: false, foreign_key: { on_delete: :cascade }
    t.string :companion_service_name, null: false
    t.string :code_digest
    t.string :code_challenge
    t.string :token_digest
    t.datetime :expires_at, null: false
    t.timestamps
  end
  add_index :session_access_tokens, :code_digest, unique: true
  add_index :session_access_tokens, :token_digest, unique: true

  create_table :dataset_reads, force: true do |t|
    t.string :dataset_name, null: false
    t.references :user, foreign_key: { on_delete: :nullify }
    t.string :companion_service_name, null: false
    t.string :report
    t.integer :records_count
    t.timestamps
  end

  create_table :user_access_tokens, force: true do |t|
    t.references :user, null: false
    t.string :name, null: false
    t.string :permission, null: false, default: "read"
    t.string :token, null: false
    t.timestamps
  end
  add_index :user_access_tokens, :token, unique: true

  create_table :organizations, force: true do |t|
    t.string :name, null: false
    t.string :postal_code
    t.timestamps
  end

  create_table :people, force: true do |t|
    t.references :organization, null: false
    t.references :manager
    t.references :owner
    t.string :type
    t.string :title
    t.string :first_name
    t.string :last_name
    t.string :email_address
    t.string :telephone_number
    t.timestamps
  end

  create_table :products, force: true do |t|
    t.references :organization, null: false
    t.string :name, null: false
    t.string :sku
    t.string :category
    t.decimal :price_amount, precision: 12, scale: 2
    t.string :price_currency
    t.string :status, null: false, default: "Draft"
    t.text :description
    t.timestamps
  end

  create_table :tags, force: true do |t|
    t.string :name, null: false
    t.timestamps
  end

  create_table :payments, force: true do |t|
    t.references :organization, null: false
    t.decimal :amount_amount, precision: 12, scale: 2
    t.string :amount_currency
    t.timestamps
  end

  create_table :secrets, force: true do |t|
    t.string :name, null: false
    t.timestamps
  end

  create_table :api_clients, force: true do |t|
    t.string :name, null: false
    t.string :email_address
    t.string :password_digest
    t.string :token
    t.string :api_key
    t.timestamps
  end

  create_table :notes, force: true do |t|
    t.references :owner, null: false
    t.references :product
    t.references :notable, polymorphic: true
    t.string :name, null: false
    t.timestamps
  end

  create_table :product_reviews, force: true do |t|
    t.references :product, null: false
    t.string :name, null: false
    t.timestamps
  end

  create_table :organization_approvals, force: true do |t|
    t.references :organization, null: false
    t.timestamps
  end
end
