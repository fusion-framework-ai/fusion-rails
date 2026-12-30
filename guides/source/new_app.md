# Creating a New Fusion Application

A Fusion application is a Rails application with the Fusion gems added and good defaults. `fusion new` runs `rails new`, adds the gems, and sets up PostgreSQL, users and sign-in, the Solid stack on one database, and three themes.

--------------------------------------------------------------------------------

## Creating the Application

Install the gem, then create the application with `fusion new`:

```bash
$ gem install fusion-rails
$ fusion new my_app
```

You need Ruby 4, Rails, and PostgreSQL running. `fusion new` creates and migrates the database. It also installs Fusion's guidance for Claude Code in `.claude/`; to leave it out, add `--skip-claude-rules`. Start the application:

```bash
$ cd my_app
$ bin/dev
```

Open http://localhost:3000 and create your account. To invite other users, make your account an administrator:

```bash
$ bin/rails runner 'User.first.update!(role: :admin)'
```

Generate a model as in any Rails application:

```bash
$ bin/rails generate model Invoice number:string client:string issued_on:date
$ bin/rails db:migrate
```

Declare `has_auto_controller` and a policy on it:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller
  policy everything: :anyone
end
```

A model with no [policy](users_and_access_control.md#declaring-a-policy) is closed to every user, administrators included, and `policy everything: :anyone` opens it to every signed-in user.

Fusion draws the routes and defines `InvoicesController`, with index, new, show and edit pages at `/invoices`.

![The index of invoices in a new application: Invoices at the top of the sidebar above the Admin and Notifications groups, an empty table with the columns Number, Client and Issued on, a search bar, and the New Invoice button](../assets/images/new_app_first_model.png)

[Auto Controller](auto_controller.md) covers `has_auto_controller` in full.

## Environment Variables

| Variable | What it is for | Set by |
|---|---|---|
| `MAILER_FROM_ADDRESS` | The From address of every email the application sends | `fusion new`, to a placeholder; change it before the application sends mail |
| `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY`, `ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY`, `ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT` | Active Record Encryption, for every encrypted attribute | `fusion new`, for development and test; for production you make three values, each with `openssl rand -hex 32` |
| `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `GEMINI_API_KEY` | The keys of the language model providers that [agents](../../fusion-agent/guides/agent.md) call; set the key for the provider of the model you use | You, before the first agent runs |
| `ELEVENLABS_API_KEY` | The key of the provider that transcribes a [dictated reply](../../fusion-agent/guides/agent.md#dictating-a-reply) | You, if the application turns dictation on |
| `DEFAULT_AGENT_MODEL` | The model an agent uses when its declaration names none; `claude-opus-5-5` by default | You, to use another model |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | The Google client that [Sign in with Google](users_and_access_control.md#sign-in-with-google) uses; the button is disabled until both are set | You, from the Google Cloud Console |
| `SOLID_QUEUE_IN_PUMA` | Runs background jobs inside Puma, with no separate worker process | You, on the server, to `1` |

Make the production encryption keys once and keep them: an attribute encrypted with one set of keys cannot be read with another.

## Default Dependencies

`fusion new` adds these gems to the Gemfile that `rails new` writes:

* `fusion-rails` and `fusion-agent`. To leave out the [agent layer](../../fusion-agent/guides/agent.md), create the application with `fusion new my_app --skip-agent`. To add `fusion-mcp`, which offers the application's models over [MCP](../../fusion-mcp/guides/mcp.md), create it with `fusion new my_app --mcp`.
* [`mission_control-jobs`](https://github.com/rails/mission_control-jobs), mounted at `/jobs`.
* [`letter_opener`](https://github.com/ryanb/letter_opener), in development.
* [`dotenv-rails`](https://github.com/bkeepers/dotenv), in development and test.
* [`capybara-playwright-driver`](https://github.com/YusukeIwaki/capybara-playwright-driver) in place of Selenium, with [`vcr`](https://github.com/vcr/vcr) and [`webmock`](https://github.com/bblimke/webmock), in test. See [Testing](testing.md).

## Default Development Configuration

Every email opens in the browser instead of being sent:

```ruby
# config/environments/development.rb
config.action_mailer.delivery_method = :letter_opener
config.action_mailer.perform_deliveries = true
```

Action Cable runs on Solid Cable, in a schema of its own in the development database. A broadcast from a job then reaches the browser, which it would not with Rails' async adapter:

```yaml
# config/database.yml
development:
  primary:
    <<: *default
    database: my_app_development
    schema_search_path: public
  cable:
    <<: *default
    database: my_app_development
    schema_search_path: solid_cable
    migrations_paths: db/cable_migrate
    max_connections: 2
```

```yaml
# config/cable.yml
development:
  adapter: solid_cable
  connects_to:
    database:
      writing: cable
  polling_interval: 0.1.seconds
  message_retention: 1.day
```

## Default Production Configuration

The application needs one PostgreSQL database in production. Solid Queue, Solid Cache and Solid Cable each keep their tables in their own schema in that database:

```yaml
# config/database.yml
production:
  primary: &primary_production
    <<: *default
    url: <%= ENV["DATABASE_URL"] %>
    schema_search_path: public
  cache:
    <<: *primary_production
    schema_search_path: solid_cache
    migrations_paths: db/cache_migrate
    max_connections: 2
  queue:
    <<: *primary_production
    schema_search_path: solid_queue
    migrations_paths: db/queue_migrate
  cable:
    <<: *primary_production
    schema_search_path: solid_cable
    migrations_paths: db/cable_migrate
    max_connections: 2
```

When `SOLID_QUEUE_IN_PUMA` is set, Puma runs the jobs, so there is no worker process to deploy:

```ruby
# config/puma.rb
plugin :solid_queue if ENV["SOLID_QUEUE_IN_PUMA"]
```

1. Set `DATABASE_URL` and `SOLID_QUEUE_IN_PUMA=1` in the server's environment.
2. On every deploy, run `bin/rails db:prepare` as a database user with the `CREATE` privilege on the database. `db:prepare` creates the three schemas before it runs the migrations.
3. After the first deploy, sign up.
4. Make your account the administrator:

```bash
$ bin/rails runner 'User.first.update!(role: :admin)'
```

### Splitting the Stores into Four Databases

To give Solid Queue, Solid Cache and Solid Cable a database each, give each connection its own URL and no `schema_search_path`:

```yaml
# config/database.yml
production:
  primary:
    <<: *default
    url: <%= ENV["DATABASE_URL"] %>
  cache:
    <<: *default
    url: <%= ENV["CACHE_DATABASE_URL"] %>
    migrations_paths: db/cache_migrate
  queue:
    <<: *default
    url: <%= ENV["QUEUE_DATABASE_URL"] %>
    migrations_paths: db/queue_migrate
  cable:
    <<: *default
    url: <%= ENV["CABLE_DATABASE_URL"] %>
    migrations_paths: db/cable_migrate
```

Set `CACHE_DATABASE_URL`, `QUEUE_DATABASE_URL` and `CABLE_DATABASE_URL` in the server's environment.

## Styling the Application

`app/assets/tailwind/themes.css` holds three daisyUI themes: `light`, `dark` and `terminal`. Each page uses `light` or `dark` to match the operating system.

![The index of invoices in each of the three themes, labeled light, dark and terminal: warm white with a black primary, slate with a blue primary, and near-black with square corners and an orange primary](../assets/images/new_app_themes.png)

To let a user choose the theme, put buttons in an element with the `theme` controller. Each button's `theme-choice` param names a theme, or `system` to match the operating system again. The choice is kept in the browser, so it applies to that browser only. A button that is an `option` target is marked while its theme is chosen:

```erb
<div data-controller="theme">
  <% %w[ system light dark terminal ].each do |theme| %>
    <%= button theme.titleize, variant: :outline, size: :sm,
          data: { action: "theme#switch", theme_choice_param: theme, theme_target: "option" } %>
  <% end %>
</div>
```

To change a color, set its variable in the theme's block:

```css
/* app/assets/tailwind/themes.css */
@plugin "./vendor/daisyui-theme" {
  name: "light";
  --color-primary: oklch(.546 .245 262.881);  /* blue-600, in place of slate-950 */
  --color-primary-content: oklch(100% 0 0);
}
```

A component takes its corners from the theme too. `--radius-field` rounds buttons, inputs, selects and the sidebar's items, `--radius-selector` rounds badges and checkboxes, and `--radius-box` rounds cards, tables, panels and alerts. To square every corner, as the `terminal` theme does, set the three to `0rem`:

```css
/* app/assets/tailwind/themes.css */
@plugin "./vendor/daisyui-theme" {
  name: "light";
  --radius-selector: 0rem;
  --radius-field: 0rem;
  --radius-box: 0rem;
}
```

To use your own logo, put your SVG in `app/views/shared/_logo.html.erb`, which every page renders. Keep `size` in the `<svg>` class, because each page passes the size it needs:

```erb
<%# app/views/shared/_logo.html.erb %>
<%# locals: (size: nil) %>
<svg class="<%= size || "w-8 h-8" %>" viewBox="0 0 24 24" fill="none" aria-hidden="true">
  <circle cx="12" cy="12" r="10" fill="#e11d48" />
  <path d="M8 12.5l3 3 5-6" stroke="#fff" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" />
</svg>
```

![The navbar of the application with the new logo: a red circle with a white tick, then the name Fresh App](../assets/images/new_app_logo.png)

To change the name beside the logo, replace the module name in `app/views/layouts/navbar/_logo.html.erb`:

```erb
<%# app/views/layouts/navbar/_logo.html.erb %>
<%= render "shared/logo", size: "w-6 h-6" %><%= Rails.application.class.module_parent_name.titleize %>
```

A new application has no `app/assets/images/logo.png`, so its emails show the Fusion mark. After you change the logo, generate the PNG and commit it:

```bash
$ bin/rails fusion_logo:rasterize
```

The task needs `vipsthumbnail`, which comes with libvips.

## Using a Bundler

We recommend the import map, for ease of development and deployment: there is no build step, and nothing to install beyond the gems.

Fusion's Stimulus controllers live in its gems, and reach the page through the import map. An application that bundles its JavaScript with esbuild needs to import them itself.

To bundle with esbuild, run:

```bash
$ bin/rails fusion_esbuild:install
```

It installs esbuild as Rails does, loads the bundle in the application, auto and sign-in layouts, and writes `app/javascript/fusion/controllers.js`, which imports and registers Fusion's controllers. Every build writes that file again, so a controller that a new version of Fusion adds needs no change to the application. It installs Node and yarn in the `Dockerfile`, as `rails new --javascript esbuild` does, and makes yarn the only package manager, in the CI workflow too. The task needs yarn.

## Configuring the Application

`fusion new` writes these initializers, each with its defaults:

* `config/initializers/money.rb`: the default currency of money attributes. See [Money](active_record_extensions.md#money).
* `config/initializers/active_record_encryption.rb`: the Active Record Encryption keys, read from the environment.
* `config/initializers/fusion_agent.rb`: the records an agent's tools can reach, the cost center its spend is charged to, and the models the application offers. See [The Agent Layer](../../fusion-agent/guides/agent.md).
* `config/initializers/ruby_llm.rb`: the provider keys, read from the environment, and the default model.
* `config/initializers/fusion_user.rb`: who can get in: direct sign-up, Sign in with Google, and the email domains an account may be created for. See [Who Can Get In](users_and_access_control.md#who-can-get-in).
* `config/initializers/google_sign_in.rb`: the Google client for Sign in with Google, read from the environment.
* `config/initializers/mission_control.rb`: the jobs page at `/jobs`, which only an admin can open. Its base controller is `app/controllers/mission_control_controller.rb`.
