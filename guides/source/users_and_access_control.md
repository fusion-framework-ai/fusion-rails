# Users and Access Control

Fusion extends standard Rails authentication with one time passcodes and highly flexible policy based declarative authorization that lets you secure access at both record and field level by role or the user's relationship with that record.

--------------------------------------------------------------------------------

## Users

### An Extension of Standard Rails Authentication

Fusion authentication builds on [standard Rails authentication](https://guides.rubyonrails.org/security.html#authentication), adding the missing parts to be production ready:

| Feature | Route helper | Path |
| --- | --- | --- |
| User registration <span class="badge fusion">Fusion</span> | `new_user_path` | `/user/new` |
| Sign in with a password <span class="badge rails">Rails</span> | `new_session_path` | `/session/new` |
| Sign in with a one time passcode <span class="badge fusion">Fusion</span> | `new_session_path` | `/session/new` |
| Sign in with Google <span class="badge fusion">Fusion</span> | `new_session_path` | `/session/new` |
| Password reset <span class="badge rails">Rails</span> | `new_password_path` | `/passwords/new` |
| User invitations <span class="badge fusion">Fusion</span> | `user_invitations_path` | `/user_invitations` |
| Users, for admins <span class="badge fusion">Fusion</span> | `admin_users_path` | `/admin/users` |
| User dashboard <span class="badge fusion">Fusion</span> | `user_dashboard_path` | `/user/dashboard` |
| Home page <span class="badge fusion">Fusion</span> | `root_path` | `/` |

New users are created with the `member` role. See [Roles](#roles).

`User` includes one concern for each part, in `app/models/user/`: `Authenticatable` for passwords, passcodes and sessions, `Role`, `Deactivatable`, `Contactable` for the name, and `Invitable`. Change a part in its concern.

### Registration

The Rails authentication generator does not include user registration. Fusion adds it, in two steps, so a new account always has an email address its owner has proved:

1. The person enters their email address, and Fusion emails them a 6-digit code.
2. They enter the code, their first and last name, and a password, and they are signed in.

The second page shows the address the code went to. A person who sees a typo there clicks **Start again** and enters it once more.

![The second page of sign-up: the code was sent to jane.doe@example.com, with a Start again link, then six boxes for the code, first and last name side by side, and the password twice](../assets/images/users_sign_up.png)

An address that already has an account gets no code. Its owner is emailed that they already have an account, with a link to sign in, and the person signing up sees the same page as anyone else, so it never says which addresses are taken. A password must be at least 12 characters. Each step is limited to 10 attempts in 3 minutes from one IP address.

To close registration, so that an invitation is the only way in, or to limit it to your own email domains, see [Who Can Get In](#who-can-get-in).

### Names

A user has a first and a last name. Registration asks for both, Sign in with Google takes them from Google, and an invitation passes on the names it was sent with. A user who signed up before names were asked for has none.

```ruby
user.name     # => "Jane Doe", or the email address for a user with no name
user.initials # => "JD", or the first letter of the email address
```

Your picture at the top right shows the initials, and its menu shows the name above the email address.

![The top of a page: the initials JD at the top right, and the menu under them with Jane Doe above admin@example.com](../assets/images/users_avatar_menu.png)

### One Time Passcodes

A user can sign in with a one time passcode instead of a password. The user requests a passcode on the sign-in page, and Fusion emails them a 6-digit code.

![The email: Your sign-in code is 941318. This code expires in 5 minutes. If you didn't request this, you can safely ignore this email](../assets/images/users_passcode_email.png)

![The page that asks for the code: We emailed you a code, six boxes for its digits, and a Verify code button](../assets/images/users_passcode_entry.png)

A passcode expires after 5 minutes, or after 5 incorrect attempts. To change these limits, edit `TTL` and `MAX_ATTEMPTS` in `User::OneTimePasscode`.

### Who Can Get In

Three settings in `config/initializers/fusion_user.rb` decide how people get an account:

```ruby
# config/initializers/fusion_user.rb
Rails.application.configure do
  config.fusion_user.enable_direct_sign_up = true
  config.fusion_user.enable_google_sign_in = true
  config.fusion_user.allowed_sign_up_email_domains = %w[ fusionframe.work hellowave.co.uk ]
end
```

| Setting | Default | What it does |
| --- | --- | --- |
| `enable_direct_sign_up` | `true` | Anyone may create an account at `/user/new`. When `false`, an invitation is the only way in: the sign-up page refuses, the sign-in page has no "Need an account?" link, and Google signs in existing users only. |
| `enable_google_sign_in` | `true` | The "Sign in with Google" button, which stays disabled until the application has a Google client. |
| `allowed_sign_up_email_domains` | `[]`, any address | The email domains an account may be created for, by signing up or through Google. A domain matches exactly, so `fusionframe.work` does not admit `mail.fusionframe.work`. A refused address is told which domains are open. Invitations and existing users are not limited. |

### Sign in with Google

The sign-in page shows "Sign in with Google", disabled until the application has a Google client. In development, a line under the button names the two environment variables to set. Google sends the person back with their verified email address. The active user with that address is signed in. An address with no account gets a new member account, since Google has proved the address is theirs, as the passcode does at sign-up. The new account takes its first and last name from Google. [Who Can Get In](#who-can-get-in) can turn the button off or limit which addresses get an account. The button follows [Google's branding rules](https://developers.google.com/identity/branding-guidelines), with the full-color "G" on a white button. It is built on 37signals' [`google_sign_in`](https://github.com/basecamp/google_sign_in) gem, which fusion-rails depends on.

#### Setting Up Google

Create the Google client in the [Google Auth Platform](https://console.cloud.google.com/auth/overview) of the Google Cloud Console:

1. Select a project from the projects menu at the top of the page, or create one for the application.
2. On [Branding](https://console.cloud.google.com/auth/branding), enter the application's name and a support email address. Under **Authorized domains**, add your production domain, such as `example.com`.
3. On [Audience](https://console.cloud.google.com/auth/audience), choose who can sign in:
   * **Internal**: only people in your Google Workspace organization.
   * **External**: anyone with a Google account.

   A new external app starts in **Testing**, which usually admits only the test users you list. The application asks only for the person's name and email address, and Google exempts that from the test-user list, so anyone can sign in while it is in Testing. Clicking **Publish app** moves it to **In production**. Neither needs a review from Google.
4. On [Clients](https://console.cloud.google.com/auth/clients), click **Create client** and choose **Web application**. Under **Authorized redirect URIs**, add `https://example.com/google_sign_in/callback`, with your own domain.
5. Click **Create**, and copy the client ID and the client secret. Keep the secret private.

Set them in the application's environment:

```bash
# .env
GOOGLE_CLIENT_ID=1234567890-abc123def456.apps.googleusercontent.com
GOOGLE_CLIENT_SECRET=...
```

To use Google in development, create a second client the same way, with the redirect URI `http://localhost:3000/google_sign_in/callback`, and put its ID and secret in your local `.env`. A separate client keeps development and production apart, as the `google_sign_in` gem recommends.

### Invitations

Use invitations when you want to control who can join your application. An administrator sends an invitation by email and chooses the role that the new user will have. The email links to a page where the invited person sets a password; from then on they sign in with it, or with a one time passcode. An invitation expires after 48 hours.

![The page an invitation's link opens: Jane Doe, jane.doe@example.com and the Member role, a warning not to proceed if the email isn't correct, and a password to set](../assets/images/users_invitation_acceptance.png)

Only an administrator can send an invitation. The policy on `User::Invitation` enforces this:

```ruby
# app/models/user/invitation.rb
policy visible_to: :admin, creatable_by: :admin, editable_by: :admin
```

The new user gets the invitation's first and last name, and its role. To carry more from the invitation onto the user, change `build_from_invitation` in `app/models/user/invitable.rb`.

An invitation's page, which an administrator opens from **User invitations**, has two buttons for when the email doesn't arrive:

* **Copy link** copies the link the email carried, so you can send it another way. It shows only while the link still works.
* Clicking **Resend** sends a new invitation to the same address, with the same name and role, and a new 48 hours. The first invitation keeps working until it expires.

![Jane Doe's invitation, opened from User invitations in the sidebar: Copy link, Resend and Edit at the top right, then her email address, a Pending status, the Member role and the date it was sent](../assets/images/users_invitation_buttons.png)

If the address is wrong, correct it with **Edit**, then click **Resend**. The page the link opens shows the address, and warns the person not to go on if it isn't theirs.

### Deactivating a User

When someone leaves, an administrator deactivates them rather than deleting them. Open **Users** from the menu under your picture, at the top right, choose the person, and click **Deactivate**. They are signed out everywhere, their one time passcodes and access tokens are deleted, and they can no longer sign in. Everything they wrote stays theirs: their comments and changes show their email address with "(former user)" beside it.

A deactivated user is never reactivated. If the person comes back, they sign up or are invited again, and become a new user with the same email address. An address belongs to one active user at a time.

```ruby
user.deactivate
user.deactivated? # => true
User.active       # the users who can sign in
```

Delete a user only to erase their data. Their comments then show "Deleted user", and their changes "System".

`User`'s policy lets members, and the roles above them, see active users only, so a deactivated user is in no dropdown. The Users page checks for an admin itself and lists everyone.

### Signing In to a Companion Service

A companion service is another server of yours with its own hostname, such as a reporting server at `reports.example.com`. Its users sign in through the application, with no second password. The service gets a token that identifies the user, and the token ends when that user signs out.

Generate the sign-in, and migrate the database:

```bash
$ bin/rails generate fusion_companion_service
$ bin/rails db:migrate
```

Register each service with the address the browser returns to and a secret from `bin/rails secret`. The service's own server needs the same secret:

```ruby
# config/initializers/fusion_user.rb
config.fusion_user.companion_services = {
  reports: { return_to: ENV["REPORTS_RETURN_TO"], secret: ENV["REPORTS_SECRET"] }
}
```

The application sends a browser back to `return_to` only, whatever a request asks for. A service without an address or a secret is off.

#### How the Service Signs a User In

The service follows OAuth's authorization code flow with [PKCE](https://www.rfc-editor.org/rfc/rfc7636):

1. The service makes a random `code_verifier` for this browser and keeps it in a cookie the page's scripts can't read. It redirects the browser to `/companion_services/reports/sign_in?code_challenge=…`, where the challenge is the verifier's SHA-256 digest in unpadded URL-safe Base64. That is PKCE's `S256`, the only method there is, so the service doesn't name it.
2. The application signs the user in, unless they already are, and redirects the browser to `return_to` with a `code`. A service that needs to know which page the user was opening can add a `state` parameter in step 1, and it comes back here.
3. The service's server exchanges the code for a token, with its secret and the verifier from the cookie. The code works once, for one minute:

   ```bash
   $ curl -X POST -H "Authorization: Bearer $REPORTS_SECRET" -H "Content-Type: application/json" \
       -d '{ "code": "…", "code_verifier": "…" }' https://app.example.com/companion_services/reports/access_token
   ```

   ```json
   {
     "token": "…",
     "expires_at": "2026-12-22T11:05:00.000Z",
     "user": { "id": "01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05", "name": "Jane Doe", "roles": ["member", "readonly"] }
   }
   ```

`roles` holds the user's role and the [roles below it](#role-hierarchies), so a service that wants a member checks for `member` and admits an admin too. `name` is `null` for a user who has none, and the service is never given the email address.

WARNING: Exchange the code on the service's server, and keep the token there. Neither the secret nor the token may reach the browser.

#### Renewing the Token

A token lasts one hour. Before it ends, the service sends it to the address that issued it and gets the same JSON, with a new token and the user's roles as they are now:

```bash
$ curl -X PATCH -H "Authorization: Bearer $REPORTS_SECRET" -H "Content-Type: application/json" \
    -d '{ "token": "…" }' https://app.example.com/companion_services/reports/access_token
```

The old token works until its own hour ends. Renewing one doesn't count as using the application, so a report left open doesn't keep a user signed in.

A token ends at once when the user signs out or is deactivated, and when they haven't used the application for two weeks. The service learns this from the 401 response to its next request. It then ends its own session and sends the browser to sign in again.

A wrong secret, code or verifier gets the same 401 response, so a service that is refused every time has the wrong secret. The `access_token` address answers 100 requests a minute from one IP address, exchanges and renewals together, and then responds with 429.

#### What the Token Opens

The token opens the application's [datasets](datasets.md), which give the service the columns you choose of the records its user may see. The application's pages and its [JSON](auto_controller.md#auto-api) refuse the token.

For anything a dataset can't give, write a controller. The service sends the token to it as `Authorization: Bearer <token>`. The controller finds the user with `Session::AccessToken.find_by_token(token)&.user`, which is `nil` once the token has ended, and applies the [policies](#enforcing-a-policy-in-a-controller) for that user. Give such a controller no action that writes.

### User Dashboard

By default, after sign-in, the user is taken to the dashboard page (via the `user_url` and the `root_url`) or the page they were trying to open. You can change this either in `after_authentication_url` in `app/controllers/concerns/authentication.rb` or by changing the redirect in the `UsersController` `show` action.

## Policy based Access Control

### Roles

Every user has a role, such as administrator or member. A policy grants access according to the role of the user.

#### Defining Roles

Roles are defined as an enum in `User::Role`. A new application has three roles:

```ruby
# app/models/user/role.rb
enum :role, { admin: "admin", member: "member", readonly: "readonly" }, default: :member, prefix: true
```

To add a role, add it to the enum. The `role` column is a string, so you don't need a migration.

New users are created with the `member` role, so a new application has no administrator. Create the first administrator in the console:

```ruby
User.find_by(email_address: "you@example.com").role_admin!
```

The role methods have a `role_` prefix, as in `user.role_member?`, because Active Record already defines `readonly?`. The exception is `user.admin?`, which has no prefix.

#### Role Hierarchies

`role_hierarchy` defines which roles include other roles. In this example, an administrator can do everything that a manager can do, and a manager can do everything that a member can do:

```ruby
# app/models/user/role.rb
role_hierarchy admin: %i[manager], manager: %i[member], member: %i[readonly]
```

A policy can only use a role that is listed in `role_hierarchy`. If a role does not include any other role, give it an empty list: `auditor: []`.

`user.has_role?(:member)` returns true for a member, and for any user whose role includes `member`.

### Declaring a Policy

A policy defines who can see, create, edit and destroy a record. You declare the policy on the model:

```ruby
# app/models/post.rb
class Post < ApplicationRecord
  belongs_to :owner, class_name: "User"

  policy do
    visible_to     :member
    creatable_by   :member
    editable_by    :owner, :manager
    destroyable_by :admin
  end
end
```

Each line is a rule. A rule has a verb, such as `editable_by`, followed by one or more checks, such as `:owner`. The user needs to pass only one of the checks.

| Check | Who passes the check |
| --- | --- |
| A role, such as `:member` | A user with that role, or with a role that includes it |
| `:admin` | An administrator |
| `:owner` | The owner of the record |
| `:anyone` | Every user |
| `:nobody` | No user |
| A derived role | See [Creating Derived Policy Roles](#creating-derived-policy-roles) |

An administrator is not given access automatically. A rule must include `:admin`, or a role that the `admin` role includes.

If a policy does not declare a verb, nobody can perform that action.

`everything:` declares all four verbs at once. A verb named beside it replaces its part:

```ruby
policy everything: :member, destroyable_by: :admin
```

WARNING: Every page of a model without a policy refuses every user. To open a model to every signed-in user, declare `policy everything: :anyone`. `bin/rails fusion_policy:missing` lists the models shown by auto views that have no policy.

Each verb adds a method to the record:

| Verb | Method | Controller actions |
| --- | --- | --- |
| `visible_to` | `post.visible_to?(user)` | `index`, `show` |
| `creatable_by` | `post.creatable_by?(user)` | `new`, `create` |
| `editable_by` | `post.editable_by?(user)` | `edit`, `update` |
| `destroyable_by` | `post.destroyable_by?(user)` | `destroy` |

`visible_to` also adds a scope to the model, which returns the records that the user can see: `Post.for_user(user)`.

The `:owner` check compares the record's `owner` to the user, and in SQL, for `for_user`, uses the `owned_by(user)` scope that the policy derives from the same `belongs_to`. If your models use a different method name, set it in an initializer:

```ruby
# config/initializers/fusion_policy.rb
FusionPolicy.owner_method = :user
```

A record owned through a collection on the user, such as the projects in `user.assigned_projects`, names the user's association with `owned_through` in its policy block instead:

```ruby
# app/models/project.rb
class Project < ApplicationRecord
  policy do
    owned_through :assigned_projects
    visible_to :owner
    editable_by :owner
  end
end
```

### Custom Policy Permissions

To add a permission of your own, declare a verb ending in `_by` in the policy, with the checks that grant it:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  policy do
    visible_to :member
    issuable_by :member
    refundable_by :admin
  end
end
```

Each verb adds a method to the record:

```ruby
invoice.issuable_by?(user)   # true for a member or an administrator
invoice.refundable_by?(user) # true for an administrator only
```

To enforce the verb in a controller of your own, pass it without `_by` as the action:

```ruby
# app/controllers/refunds_controller.rb
def create
  @invoice = Invoice.find(params[:invoice_id])
  authorize!(@invoice, action: :refundable)
  @invoice.refunds.create!
  redirect_to @invoice
end
```

A user the verb refuses gets the Not authorized page, with status 403 Forbidden. A nested auto controller enforces a verb of its parent with [`authorized_by_parent:`](auto_controller.md#custom-policy-permissions).

### Enforcing a Policy in a Controller

[Auto Controller](auto_controller.md) is the recommended approach, because it enforces policies by default. A model that declares `has_auto_controller` needs no controller code.

Auto Controller applies the policy to every page and every JSON response. It hides the buttons for actions that the user is not allowed to perform, and it responds with 403 Forbidden when a request is denied.

If you write your own controller, include `FusionPolicy::Authorizable`. Use `authorized_scope` to load a list of records, and `authorize!` to check a single record:

```ruby
# app/controllers/posts_controller.rb
before_action :set_post, only: %i[show edit update destroy]

def index
  @posts = authorized_scope(Post.all)
end

private
  def set_post
    @post = Post.find(params[:id])
    authorize!(@post)
  end
```

`authorize!` uses the name of the controller action to decide which verb to check, so a single call in `set_post` covers `show`, `edit`, `update` and `destroy`.

In development and test, Fusion raises `FusionPolicy::MissingAuthorization` if an action renders a response without calling `authorize!` or `authorized_scope`.

In your own code, a policy is only applied when you call it. `Post.all` returns every post, so use `Post.for_user(user)` to load only the posts that the user can see.

### Creating Derived Policy Roles

A derived role is worked out from the user and the record, not stored on the user. Define it with `FusionPolicy.define_check` and two lambdas, each given the user. The `ruby:` lambda runs on one record, so it can read the record's attributes. The `sql:` lambda runs on the model class and returns the records that pass:

```ruby
# config/initializers/fusion_policy.rb
FusionPolicy.define_check :teammate,
  ruby: ->(user) { team_id == user.team_id },
  sql:  ->(user) { where(team_id: user.team_id) }
```

With no user, as in a job or a mailer, every check fails and `for_user` returns no records, except `:anyone`. Your lambdas are never given `nil`. To write a check for a visitor who is not signed in, declare it with `anonymous: true`, and it is given `nil` too.

Name it in a policy like any role:

```ruby
# app/models/project.rb
class Project < ApplicationRecord
  belongs_to :team

  policy visible_to: [ :teammate, :admin ], editable_by: :teammate
end
```

A check on one record runs the `ruby:` lambda:

```ruby
project.visible_to?(user)   # true when the project belongs to the user's team
project.editable_by?(user)  # the same check
```

A query runs the `sql:` lambda:

```ruby
Project.for_user(user)      # a teammate: the projects WHERE team_id = the user's team
```

An auto controller uses both: its index loads `Project.for_user(user)`, and each page checks its record with `visible_to?` or `editable_by?`.

The two lambdas state one rule twice, so test that they agree. See [Testing Policies](testing.md#testing-policies).

### Field Level Policy Checks

A field level policy check restricts who can read a single field of a record:

```ruby
# app/models/salary_record.rb
policy do
  visible_to :manager, :owner

  field(:amount) { visible_to :manager, :owner }
  field(:notes)  { visible_to :manager }
end
```

If a user is not allowed to read a field, the field is shown as `[restricted]` on a page and as `null` in JSON. The user cannot change the field either.

Inside a user authenticated controller action, `Current.user` is set, and the field level policy checks apply to that user. When you need to set the user explicitly you can:

```ruby
record.viewed_by(user).notes
```

WARNING: If no user is set, every field is readable. A job or a mailer that renders a record for a user has no `Current.user`, so it reads the record through `viewed_by(user)`.
