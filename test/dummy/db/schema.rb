# Plain columns throughout, so the schema loads before any extension is consulted.
ActiveRecord::Schema[8.1].define do
  create_table :users, force: true do |t|
    t.string :email_address, null: false
    t.string :password_digest, null: false
    t.string :role, null: false, default: "member"
    t.timestamps
  end
  add_index :users, :email_address, unique: true

  create_table :sessions, force: true do |t|
    t.references :user, null: false
    t.string :ip_address
    t.string :user_agent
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

  create_table :user_oauths, force: true do |t|
    t.references :user, null: false
    t.references :access_token
    t.string :client_id, null: false
    t.string :client_name, null: false
    t.string :redirect_uri, null: false
    t.string :code_challenge, null: false
    t.string :permission, null: false, default: "read"
    t.string :code
    t.timestamps
  end
  add_index :user_oauths, :code, unique: true
  add_foreign_key :user_oauths, :user_access_tokens, column: :access_token_id, on_delete: :cascade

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
