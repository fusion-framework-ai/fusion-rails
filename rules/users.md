---
paths: app/models/user.rb, app/models/user/**, app/controllers/users_controller.rb, app/controllers/sessions_controller.rb, app/controllers/passwords_controller.rb, app/controllers/user/**, app/controllers/admin/**, app/views/users/**, app/views/sessions/**, config/initializers/fusion_user.rb, app/datasets/**
---

# Users: Fusion rules

## Sign-in, sign-up and invitations are already there

Fusion extends Rails' authentication with sign-up that proves the email address, one time passcodes, Sign in with Google, invitations and deactivation. Do not add Devise or another authentication gem, and do not build any of these again. (`users_and_access_control.md › An Extension of Standard Rails Authentication`)

## Decide who can get in with the settings

`config/initializers/fusion_user.rb` holds `enable_direct_sign_up`, `enable_google_sign_in` and `allowed_sign_up_email_domains`. Change a setting rather than the controllers. (`users_and_access_control.md › Who Can Get In`)

```ruby
# Good
config.fusion_user.enable_direct_sign_up = false
config.fusion_user.allowed_sign_up_email_domains = %w[ example.com ]
```

## A role is a value of the `role` enum, ordered by `role_hierarchy`

Add a role to the enum and to `role_hierarchy`, and name it in policies. Check a role with `user.has_role?(:member)`, which counts the roles above it, or a `role_` method such as `user.role_member?`. Never add a boolean such as `admin` or `manager` to `users`. (`users_and_access_control.md › Roles`)

```ruby
# Good
enum :role, { admin: "admin", manager: "manager", member: "member", readonly: "readonly" }, default: :member, prefix: true
role_hierarchy admin: %i[manager], manager: %i[member], member: %i[readonly]

# BAD, DO NOT DO THIS
add_column :users, :manager, :boolean
```

## A user who leaves is deactivated, not deleted

`user.deactivate` signs them out everywhere and keeps their authorship. Look users up through `User.active`. Destroy a user only to erase their data. A deactivated user is never reactivated: a person who comes back becomes a new user. (`users_and_access_control.md › Deactivating a User`)

```ruby
# Good
User.active.find_by(email_address: params[:email_address])

# BAD, DO NOT DO THIS
User.find_by(email_address: params[:email_address])
user.destroy # when the person has only left
```

## Another server signs its users in as a companion service

Give a reporting server, or any other server of the application's owner, its access with `bin/rails generate fusion_companion_service`. Never share the session cookie with it, which lets it do everything the user can, and never store a user's access token in it, which outlives the user's sign-out. (`users_and_access_control.md › Signing In to a Companion Service`)

## A companion service reads the application's records from a dataset

Generate the datasets with `bin/rails generate fusion_dataset`, then add a class to `app/datasets` that names a model and its columns. Write a controller for the service only when a dataset can't give what it needs, and never give the service the database. (`datasets.md › Declaring a Dataset`)

```ruby
class InvoicesDataset < ApplicationDataset
  records Invoice, -> { where.not(status: :draft) }
  columns :id, :number, :client_id, :status, :issued_at
end
```

List an association's key and not a method that reads the other record, because the policy does not check what a method reads from another record. Name no column that identifies a person unless the report shows it. (`datasets.md › Declaring a Dataset`)

## The signed-in user is `Current.user`

Read the user from `Current.user`. Do not pass the user down through method arguments to reach a model, and do not read it from the session yourself. A job, a mailer or the console has no `Current.user`; there, read a restricted field through `viewed_by(user)`. (`users_and_access_control.md › Field Level Policy Checks`)


# Users: Rails rules

## Authentication is Rails' own

The app's sign-in is the code Rails' authentication generator writes, extended by Fusion: `Authentication`, `Session`, `Current`. Do not add Devise or another authentication gem. ([Rails Guides: Securing Rails Applications, "Authentication"](https://guides.rubyonrails.org/security.html#authentication))

## The request's context is `Current`

Per-request state, such as the session and the user, lives in `Current`, an `ActiveSupport::CurrentAttributes`. Do not pass it through arguments to reach a model. ([Rails API: ActiveSupport::CurrentAttributes](https://api.rubyonrails.org/classes/ActiveSupport/CurrentAttributes.html))
