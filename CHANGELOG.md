# fusion-rails Changelog

## Unreleased

* `has_auto_controller` takes `mcp:`, which offers the model's actions to an MCP client, such as Claude, at `/mcp`, in revision 2026-07-28 of the protocol. `mcp: :read_only` offers `index` and `show`, `mcp: :read_write` offers all five actions, `mcp: :write_only` offers `create` and `update`, and `mcp: { only: %i[ show destroy ] }` offers the actions it names. `has_nested_auto_controller` takes `mcp:` too. A client is offered the five actions and names the model by `resource`, its Rails route name, such as `invoices`. Each call runs the auto controller's own action as the client's user, so the scope, the policy, the field level policy checks and the permitted attributes are those of the pages, and the answer is the JSON of `api: :simple`. An action offered with `mcp:` also answers a JSON request, as with `api: :simple`, because an MCP call is that request.
* An OAuth client, such as Claude, signs a user in and receives one of the user's access tokens. The user clicks **Authorize** on a page that names the client, and the token then appears on the Access tokens page, where revoking it disconnects the client. The sign-in is OAuth 2.1 with PKCE, for a client that names itself by a client ID metadata document. An MCP client finds the sign-in from `/mcp` itself. `bin/rails generate fusion_user_access_token` adds `User::Oauth` and its page at `/user/oauth/new`.
* `bin/rails generate fusion_user_access_token` writes `config/brakeman.ignore`, so `bin/brakeman` passes in a new application. Brakeman warns of the redirect that sends a user back to an OAuth client, which OAuth requires and `User::Oauth` checks first.

### Upgrading

* Run `bin/rails generate fusion_user_access_token` again and `bin/rails db:migrate`. A model can declare `mcp:` only after this, because the generator writes `app/controllers/api_controller.rb`, which `Auto::McpController` inherits from. The generator also adds `User::Oauth`, its controllers, pages, routes and migration, and asks before it replaces `app/models/user/access_token.rb`, which gains `User::AccessToken.from_oauth`: answer yes, or add the method by hand if you have changed the file. In the files the application already has, it adds one association to `app/models/user.rb` and the routes to `config/routes.rb`.
* The generator also writes `config/brakeman.ignore`. If the application has that file already, answer no when the generator asks to replace it, then run `bin/brakeman -I` and ignore the redirect in `app/controllers/user/oauths_controller.rb`.

## 0.1.0 (2026-12-29)

* `fusion new` writes a Gemfile that takes fusion-rails and fusion-agent from RubyGems, at the version of the installed gem, as in `gem "fusion-rails", "~> 0.1.0"`. Before, every new application took both from `main` on GitHub. `fusion new my_app --main` still does.
* `fusion new` adds no `FUSION_GITHUB_TOKEN` to the new application's CI workflow. The repository is public, so `bundle install` needs no token there.
* `fusion new` works on a machine that has never installed the `capybara-playwright-driver` gem. Before, it stopped at "Could not find gem 'capybara-playwright-driver'". `bin/rails generate fusion_esbuild:install` had the same fault with `jsbundling-rails`.
* A search or a page of rows that can't be fetched, as when the network is down, shows the rows that were on screen again, with the message "The results couldn't be loaded. Check your connection and try again." Before, a search left the spinner showing and no rows until the page was reloaded, and a click on Next did nothing. Typing in the box or choosing a filter then sends the search again, where the same search as the one that failed was not sent. An app's own copy of `_collection.html.erb` gets its rows back without the message until it is made again from the new template, which draws the message in an element with `data-search-target="error"`.
* A link in an index's rows opens its page: a polymorphic association's link, and any link or form in an app's own item partial, such as `app/views/products/_product.html.erb`. Before, the index showed "Content missing" in place of its rows: the rows sit in a Turbo frame, and Turbo loaded the link into the frame. The frame around the rows now has `target="_top"`, so an app's partial needs nothing added to its links. Previous and Next still load into the frame. The link to an attached file, in a row, on a card and on a record's page, is left to the browser, so a file whose name has no extension, such as `LICENSE`, downloads. In a row or a card, that click did nothing before.
* A search on an index, or on a record's tab, redraws only the rows and the pagination. The search box, the filters and the Table and Card view buttons stay where they are. Before, each response replaced the box being typed in. A response that arrived mid-typing then set off a loop: the box lost focus and sent its text at once, and the next response replaced it again. The rows and the box flipped between two searches until the page was reloaded. Leaving the box no longer sends the search. The count beside an index's heading now follows the search, where it kept the total from when the page loaded. The frame `auto-collection-<route key>` still holds the whole collection, on an index and on a tab. A search redraws a new frame inside it, `auto-collection-<route key>-rows`. An app's own `index.html.erb` must answer a request from a Turbo frame with the frame the request names, `turbo_frame_tag request.headers["Turbo-Frame"]`, as Fusion's index does: one that always answers with `auto-collection-<route key>` leaves a search with no rows to show. An app's own copy of `_collection.html.erb` or `_search_bar.html.erb` must be made again from the new template. The search needs the rows frame, which an older `_collection.html.erb` doesn't draw. An older `_search_bar.html.erb` has a `blur->search#blur` action, which names a method that's gone, and a spinner, which now lives in the rows frame.
* A search finds nothing in a model that has no column the user may search, where it found every record. Such a model has no string or text column, or a field policy withholds each one from the user.
* A model says which of its attributes are sensitive, with `mark_as_sensitive :bank_bsb, :bank_account_number`. `Supplier.sensitive_attributes` answers for one model and `FusionRails.sensitive_attributes` for every model together, for code that writes data somewhere else, such as a record of errors. Nothing changes on Fusion's own pages: a sensitive attribute is shown, taken, searched and logged as before. An application that marks nothing as sensitive has nothing to do.
* A comment is written in a rich text editor, [Lexxy](https://github.com/basecamp/lexxy), and its body is Action Text. In the editor, typing `@` offers the active users who can see the record the comment is on, and choosing one mentions them. A mentioned user sees the mention under a bell in the navbar, which counts the unread ones, and gets an email. The bell's See all link opens `/mentions`, the index of the user's mentions, read and unread, newest first. It is an auto controller's index, so it has paging and a search, which finds a mention by the text of its comment or by who made it, and `app/views/mentions/_mention.html.erb` draws each one, with its author and its record as chips where the user can open their pages. The generator runs `fusion_mention` for the chips in an application that has none. A file dropped on the editor is attached to the comment: an image shows in the comment and any other file as a link, up to `config.fusion_comment.max_attachment_size`, which is 25 MB. A body written as Markdown, as an agent or an API client writes it, is stored as the HTML it makes. The comments table keeps a text-only copy of the body in `plain_text_body`, which search and the change log read. `bin/rails generate fusion_comment` adds the `lexxy` gem and the Active Storage and Action Text tables to an application.
* An author who names themselves in a comment gets no mention. Before, they got one already marked read, which the index of their mentions listed as "mentioned you". Mark all read on the bell marks each mention through `user.read_all_mentions!`, so a mention's row in the index, which is cached by its record, loses its Unread badge. Before, it updated the rows in one query that left `updated_at` alone, and a cached row kept the badge. A mention is marked read with `mention.read!`, which `Mention::Readable` holds with `read?` and the `unread` scope. `User::Mentionable` no longer defines `to_editor_content_attachment_partial_path`, which neither Action Text 8.1 nor Lexxy calls: Lexxy draws a mention in the editor from `to_attachable_partial_path`.
* The JSON of a record gives a rich text attribute as its HTML, where it gave Action Text's own record.
* `bin/rails fusion_esbuild:install` imports Lexxy from its package in an application that has comments.
* A cassette recorded with `fusion_system_tests/vcr` keeps an ElevenLabs key out, as it keeps the other providers' keys out. The key travels in the `Xi-Api-Key` header, which no filter covered.
* A nested auto controller is defined under its parent's namespace even when the application has a top-level module of the same name. A folder such as `app/controllers/participation_requests/` makes a top-level `ParticipationRequests`, which Ruby also finds when Fusion looks inside `Review` for `Review::ParticipationRequests`. The controller went into the top-level module, and its pages answered with a missing controller.
* The change log records only what a record's columns hold. An attribute no column holds, such as a name a form sends back, starts every request empty, so it was logged as changed every time the form was saved.
* `assert_response_success` requests each frame the page loads after it, such as a tab's rows, and fails on one that does not load, naming the frame and its address. A tab whose rows failed to load passed every test, because the rows load in a request of their own. A workflow test may now fail on such a page, which showed its users an error.
* A record has no tab for a child whose nested controller only creates it, such as an approval declared `only: %i[ create ]`, and its JSON gives no URL for that child's list. The tab loaded the list from the nested controller's address, which only a POST answers, and showed a routing error. Show such a child through the record's own attributes instead, such as its status or an `approved_by` method. Saving or cancelling its form returns to the record without naming the tab.
* A boolean reads "Yes" or "No" on a record's page, in the index and on a card. A false value showed a dash, as if nobody had answered, and a true one read "true".
* A badge leaves a minor word, such as "and" or "of", in lower case after its first word: a role stored as `risk_and_compliance_officer` reads "Risk and Compliance Officer", where it read "Risk And Compliance Officer".
* The filter of an enum whose name ends in "by" or "to", such as `checked_by`, offers "Checked by anyone" as its first choice, where it offered "All Checked bies".
* A badge keeps its value on one line. daisyUI gives a badge a fixed height, so a value such as "Participation Requested" that wrapped in a narrow table column spilled out of its badge.
* A task that follows `db:prepare` or `db:migrate` in the same command, such as `bin/rails db:prepare db:seed`, reaches the application's database. Before, on Postgres, `db:create_solid_schemas` left the connection on Postgres's own `postgres` database once the application's database existed, and the task that followed found no tables.
* A new application gets daisyUI 5.8.3, where it got 5.5.14. Fusion's views and templates no longer carry `input-bordered`, `select-bordered`, `textarea-bordered` or `file-input-bordered`, which daisyUI 5 does not have: an input has its border without one. Under 5.8.3 an active button, such as the chosen one of the index's Table view and Card view buttons, is a shade lighter. A disabled button at the end of a join, such as Next on the last page, keeps its end border. A badge in a flex row no longer shrinks, and for a user who asks for reduced motion the loading spinner turns slowly, where it turned at full speed.
* The sign-in, sign-up and invitation pages' faint text and the show-password eye are `base-content` at 60%, where they were at 40% or 50%: the "or" between the sign-in buttons, the password hints, the invitation's Name, Email and Role labels, and the dashboard's "Coming soon". On white, 40% reads 2.85:1 and 50% reads 3.95:1, below the 4.5:1 text needs and, for the eye, the 3:1 an icon needs. At 60% they read 5.74:1, the shade the other hints already use.
* An upgrade of Fusion redraws the rows an index cached before it. A row's cache key covered its record, its controller, its parent and its viewer, but not the code that draws it: Rails' template digest sees only the templates a view renders by name, not a badge or a cell a helper draws. So after an upgrade changed the badges' corners, rows kept their old badges until their record changed. The key now carries `FusionRails.views_digest`, a fingerprint of Fusion's views, helpers and cell classes.
* The sign-in page's two outline buttons, Sign in with password and Email a sign in code, are in the text color, and fill with it on hover. They were in the theme's primary on a fixed white. A theme checks its primary against `primary-content`, not against white, so an orange or a pale primary read below 4.5:1, and a dark theme put light text on white. Without a color, an outline button fills on hover with `base-200`, the page's own ground, so the buttons set the fill themselves.
* The global search's "See all results" link is in the text color, in medium weight, where it was in the theme's primary, which a theme does not check against its surfaces.
* An index of the app's own can filter by the dropdowns above it with `AutoController.filter_in_scope(model, scope, params)`, as an auto index does. The admin Users page uses it, so choosing a role now keeps only the users who hold it, where it changed nothing. The test it installs checks this, and Fusion has a test of the dropdowns on an index.
* Fusion's components take their corners from the theme, where each had a fixed `rounded-*` class that no theme could change. A button, an input, a select and the sidebar's active item follow `--radius-field`, a badge follows `--radius-selector`, and an alert, the search dropdown and the search results follow `--radius-box`. A theme that sets `--radius-field: 0rem`, such as `terminal`, now has square buttons. A new application's `light` and `dark` themes set `--radius-field` to `1rem`, so its buttons and inputs look as they did. Its badges, which were pills, follow `--radius-selector` as a checkbox does, and have that token's `0.375rem` corners.
* The models rule names a subclass in its parent's plural namespace, ending in the parent's name, such as `Requirements::BankAccountRequirement < Requirement` in `app/models/requirements/`, never `Requirement::BankAccount`.
* Each field of an auto form has a `<label for>` naming its input, where the name was a `<legend>`, so a screen reader announces the field and `fill_in "Number"` finds it. The form looks as it did. The `field` helper takes `for:`, the id of the input its label names.
* A nested auto controller creates a record once when the record's own callbacks save its parent, such as a line item that updates its invoice's total. Before, it was created twice.
* A nested auto controller assigns a new record's values once it has joined its parent, so a record that updates its parent through `accepts_nested_attributes_for` updates that parent. Before, Rails assigned the values first, and the nested attributes built a second, empty parent.
* First public release.
* A comment names its author by name, as the change log does, where it showed the author's email address.
* An administrator can resend an invitation, and copy its link, from the invitation's page. Resending sends a new invitation to the same address; the first one keeps working until it expires.
* The invitations list shows the date each invitation was sent, and no longer shows an expired invitation as pending.
* A user has a first and a last name. Sign-up asks for both, Sign in with Google takes them from Google, and an invitation gives its names to the user who accepts it. The avatar shows the user's initials, and its menu shows the name.
* The sign-up page shows the address the 6-digit code was sent to, with a link to start again.
* The `User` that `fusion_user` writes includes one concern for each part: `Authenticatable`, `Role`, `Deactivatable`, `Contactable` and `Invitable`.
* The sign-in page shows "Sign in with Google" disabled until the application has a Google client, where it was hidden. In development, a line under the button names `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET`.
* The parent's tab offers a New button again for a model nested inside its parent, such as `Invoice::LineItem` under `Invoice`.
* A record's page shows its Changes tab again. `Change` has a policy that lets every user read the log, since a model without a policy has been refused on every page.
* The Fusion logo is the orbit mark, two arcs around a dot. It is on every page, in email, and is a new application's icon.
* A model defined inside the parent it nests under, such as `Invoice::LineItem` with `has_nested_auto_controller Invoice`, is named relative to the parent. Its routes are at `/invoices/:invoice_id/line_items`, its route helpers are `invoice_line_items_path` and `invoice_line_item_path`, and its form posts `params[:line_item]`. Before, the routes, the helpers and the form each named the invoice twice, as in `invoice_invoice_line_items_path`.
* Two models that would route under the same name raise an error when the application boots. Before, their routes merged, and one controller answered both.
* A column with `code` in its name, such as `postal_code`, shows in the auto views. Before, the `google_sign_in` gem's `:code` log filter matched it, so the pages, the form, the JSON and the search left it out. The filter now matches only the parameter named `code`.
* The New User invitation form selects the Member role, the role a new user gets. Before, it selected Admin, the first role in the list.
* The sign-in page gives each form's fields their own ids, `password_email_address` and `password_password` in the password form and `passcode_email_address` in the passcode form, and each label points at its own field. Before, both forms had an `email_address` field with the id `email_address`, so the page was invalid HTML and the passcode form's Email label pointed at the password form's field. The fields' names are unchanged.
* The navbar and the sign-in pages have a theme picker: System, Light or Dark. The navbar shows it beside the avatar, and the sign-in pages in their top-right corner. System follows the computer's own setting, as every page did before, and the choice is kept in the browser. The theme controller marks the chosen button `aria-pressed`, on the design system page too.
* Email takes its colors and corners from the application's light theme. The page behind the card, the card, the text, the links and the footer are the theme's, where they were a fixed grey, white and #333. The card takes `--radius-box`. The invitation's Accept button is the theme's primary button, with the corners of `--radius-field`, where it was a black outline pill. The account-exists email's Sign in link is that button too. A rebrand of the theme reaches the email with no template changed. `FusionRails::MailTheme` reads the light theme and works its `oklch()` colors out as hex, which mail clients read. A mailer's views have `mail_color`, `mail_radius` and `mail_button` for their own inline styles. The footer is the theme's text at 60%, which passes contrast on the page color, where #999999 did not.
* Email's header is the logo, 32px tall, with the application's name beside it, as the navbar shows them, in line with the card's text. It was the logo alone, centred, at 120px wide: a wordmark stood out over the text, and its weight, all in its letters, sat to one side of centre. The footer is in line with the text too.
* An auto controller answers `form_replaced?(:new)` and `form_replaced?(:edit)`: whether the form that action loads into a frame is the application's own, which is a `_form` or `_form_panel` partial, or an `inline_new` or `inline_edit` page, in the application's views. fusion-agent asks it before offering an agent the fields of a nested child, which Fusion's own form does not render.
* The mentions test that `bin/rails generate fusion_comment` writes no longer asserts on the CSS classes a mention is drawn with. It reads the mention's button by its text, so restyling a mention does not fail the test.

### Upgrading

The templates named below are in the fusion-rails gem, under `$(bundle show fusion-rails)/lib/generators/`. Where the application has changed its own copy of a file, merge the gem's changes into it by hand.

* To give an application that has comments the rich text editor, mentions and files, run `bin/rails generate fusion_comment`, then `bin/rails db:migrate`. The generator asks before it replaces a file the application has changed. In `app/models/comment.rb`, take the new file and put the application's `has_nested_auto_controllers` line back. The migration renames the `body` column of `comments` to `plain_text_body` and gives each comment its body as rich text, so in the application's own code a query on `comments.body` reads `comments.plain_text_body`, and `comment.body` is rich text. If `app/views/layouts/_navbar.html.erb` has no `<%= render "layouts/theme_picker" %>` line, add `<%= render "mentions/bell" if authenticated? %>` to it where the bell belongs.
* In an application that already has `test/integration/mentions_test.rb`, copy `fusion_comment/templates/test/integration/mentions_test.rb` over it, so the test no longer depends on a mention's CSS classes.
* To take daisyUI 5.8.3, download its two files over the ones in `app/assets/tailwind/vendor/`. They are the files in `auto_controller/templates/tailwind/vendor/`.

  ```bash
  curl -fsSL -o app/assets/tailwind/vendor/daisyui.js https://github.com/saadeghi/daisyui/releases/download/v5.8.3/daisyui.js
  curl -fsSL -o app/assets/tailwind/vendor/daisyui-theme.js https://github.com/saadeghi/daisyui/releases/download/v5.8.3/daisyui-theme.js
  ```

  The themes in `app/assets/tailwind/themes.css` need no change: 5.8.3 reads the same options and tokens.
* Delete `input-bordered`, `select-bordered`, `textarea-bordered` and `file-input-bordered` from the application's own views, as in the templates under `fusion_user/`, `fusion_user_invitation/` and `fusion_user_access_token/`. They do nothing, so the pages look the same without them.
* To keep the sign-in page's outline buttons readable in any theme, in `app/views/sessions/new.html.erb` change `btn btn-outline btn-primary [&:not(:hover)]:bg-white` to `btn btn-outline [&:not(:hover)]:bg-base-100 hover:[--btn-bg:var(--color-base-content)] hover:[--btn-fg:var(--color-base-100)]` on the Sign in with password and Email a sign in code buttons, as in `fusion_user/templates/views/sessions/new.html.erb`.
* To keep the `1rem` corners of buttons, inputs and the sidebar's items, set `--radius-field: 1rem;` in the `light` and `dark` blocks of `app/assets/tailwind/themes.css`, as in `auto_controller/templates/tailwind/themes.css`. Without it they take the theme's `--radius-field`.
* To let the theme round inputs, selects and textareas, delete the rule under `/* Rounded form controls */` from `app/assets/tailwind/application.css`, as in `auto_controller/templates/tailwind/application.css`. While it stays, they keep `1rem` corners whatever the theme sets.
* Copy `auto_controller/templates/tailwind/fusion-auto-controller.html` to `app/views/layouts/fusion-auto-controller.safelist.html`, so Tailwind generates the `rounded-field` the search bar now uses and the `whitespace-nowrap` a badge now uses.
* A child whose nested controller's `only:` leaves out `index`, such as `only: %i[ new create ]`, loses its tab, and with it the tab's New button. If users reached its form from that button, add a button to the parent's `_additional_action_buttons.html.erb`, as `auto_controller.md › Adding Buttons to the Show Page` shows. A tab picked with `render "tabs", only:` is left out too.
* To let the theme round the buttons on the sign-in, sign-up, password, invitation, access token and comment pages, delete `rounded-2xl` from each button's `class` in those views, as in their templates under `fusion_user/`, `fusion_user_invitation/`, `fusion_user_access_token/` and `fusion_comment/`. In `app/views/layouts/navbar/_user.html.erb`, delete `rounded-2xl` from the Sign in link and change the menu's `rounded-xl` to `rounded-box`, as in `auto_controller/templates/layouts/navbar/_user.html.erb`.
* To name a comment's author, change `comment.user&.email_address` to `comment.user&.name` in `app/views/comments/_comment.html.erb`, as in `fusion_comment/templates/views/comments/_comment.html.erb`.
* To keep attributes no column holds out of the change log, in `app/models/concerns/change_trackable.rb` add `.slice(*self.class.column_names)` after `saved_changes` in `record_update_change` and after `attributes` in `tracked_attributes`, as in `fusion_change/templates/models/concerns/change_trackable.rb`.
* Add the name columns:

  ```bash
  bin/rails generate migration AddNamesToUsers first_name:string last_name:string
  bin/rails db:migrate
  ```

  Then copy `fusion_user/templates/models/user/contactable.rb` to `app/models/user/contactable.rb`, and add `include Contactable` to `User`.
* To ask for names at sign-up and take them from Google, copy these four:
  * `fusion_user/templates/controllers/users_controller.rb` to `app/controllers/users_controller.rb`
  * `fusion_user/templates/controllers/user/sign_ups_controller.rb` to `app/controllers/user/sign_ups_controller.rb`
  * `fusion_user/templates/controllers/user/google_sign_ins_controller.rb` to `app/controllers/user/google_sign_ins_controller.rb`
  * `fusion_user/templates/views/user/sign_ups/edit.html.erb` to `app/views/user/sign_ups/edit.html.erb`
* To show "Sign in with Google" disabled until the application has a Google client, copy these two:
  * `fusion_user/templates/models/user/sign_up.rb` to `app/models/user/sign_up.rb`
  * `fusion_user/templates/views/sessions/new.html.erb` to `app/views/sessions/new.html.erb`
* To show the Changes tab, add a policy to `app/models/change.rb`, as in `fusion_change/templates/models/change.rb`:

  ```ruby
  policy do
    visible_to :anyone
  end
  ```
* To give a new user the invitation's names, add `first_name: invitation.first_name, last_name: invitation.last_name` to the `new` call in `User.build_from_invitation`, in `app/models/user.rb`.
* To resend invitations and copy their links, copy these three:
  * `fusion_user_invitation/templates/models/user/invitation.rb` to `app/models/user/invitation.rb`
  * `fusion_user_invitation/templates/controllers/user_invitations/resends_controller.rb` to `app/controllers/user_invitations/resends_controller.rb`
  * `fusion_user_invitation/templates/views/user/invitations/_additional_action_buttons.html.erb` to `app/views/user/invitations/_additional_action_buttons.html.erb`

  Then add this route above `AutoController.draw_routes`:

  ```ruby
  resources :user_invitations, only: [] do
    scope module: :user_invitations do
      resource :resend, only: :create
    end
  end
  ```

* To have the New User invitation form select Member, add `default: :member` to the role enum in `app/models/user/invitation.rb`, as in `fusion_user_invitation/templates/models/user/invitation.rb`:

  ```ruby
  enum :role, User.roles, default: :member, prefix: true
  ```

* To give each sign-in form's fields their own ids, copy these two:
  * `fusion_user/templates/views/sessions/new.html.erb` to `app/views/sessions/new.html.erb`
  * `fusion_user/templates/test/integration/sign_in_page_test.rb` to `test/integration/sign_in_page_test.rb`
* To show the initials and the name in the avatar, copy `auto_controller/templates/layouts/navbar/_user.html.erb` to `app/views/layouts/navbar/_user.html.erb`. Then take the `avatar_for` method from `auto_controller/templates/helpers/application_helper.rb` into `app/helpers/application_helper.rb`.
* To use the new icon, copy `auto_controller/templates/public/icon.svg` to `public/icon.svg`, and `auto_controller/templates/public/icon.png` to `public/icon.png`.
* Moving an existing `User` into the concerns is optional. It works as it is.
* A model defined inside the parent it nests under, such as `Project::WorkOrder` with `has_nested_auto_controller Project`, takes shorter names. For each one:
  * Rename its nested route helpers. `project_project_work_orders_path` becomes `project_work_orders_path`.
  * If the model also has a top-level controller, from `has_auto_controller`, rename those routes too. `/project_work_orders` and `project_work_orders_path` become `/work_orders` and `work_orders_path`.
  * Post its fields under the short name, in tests and in the application's own forms: `params: { work_order: { ... } }`, not `project_work_order:`.
  * Remove a `path:` that only shortened its URL, such as `path: "work_orders"`.
  * Tell any API client to send the record's attributes under the `work_order` key of the JSON body. A JSON:API document gives its type as `work_orders`.

  The controller's instance variable, such as `@project_work_order`, stays as it is.

* To give the application the theme picker, copy `auto_controller/templates/layouts/_theme_picker.html.erb` to `app/views/layouts/_theme_picker.html.erb`. Render it in `app/views/layouts/_navbar.html.erb`, on the line before the user menu: `<%= render "layouts/theme_picker" %>`. In `app/views/layouts/auth.html.erb`, render it first in the `body`, as in `fusion_user/templates/views/layouts/auth.html.erb`:

  ```erb
  <div class="absolute top-4 right-4">
    <%= render "layouts/theme_picker" %>
  </div>
  ```

* To theme the application's email, merge the gem's `fusion_user/templates/views/layouts/mailer.html.erb` into `app/views/layouts/mailer.html.erb`. In `app/views/user/invitation_mailer/invite.html.erb`, give the Accept link as `<%= mail_button "Accept invitation →", user_invitation_acceptance_url(@invitation.token) %>`, as in `fusion_user_invitation/templates/views/user/invitation_mailer/invite.html.erb`. Make the Sign in link in `app/views/user/sign_up_mailer/account_exists.html.erb` a button the same way, as in `fusion_user/templates/views/user/sign_up_mailer/account_exists.html.erb`. A button in the application's own emails is `<%= mail_button "Label", url %>` too. If the application puts a line between the logo and its name in the navbar, put one in the email's header too: a cell of `width: 1px` and `background-color: <%= mail_color(:base_content, opacity: 0.3, on: :base_200) %>` between the logo's and the name's.
* To take the gems from RubyGems in an application that takes them from GitHub, replace their lines in the Gemfile with `gem "fusion-rails", "~> 0.1.0"` and `gem "fusion-agent", "~> 0.1.0"`, then run `bundle install`.
* In `.github/workflows/ci.yml`, remove the `env:` block that sets `BUNDLE_GITHUB__COM`, and delete the `FUSION_GITHUB_TOKEN` secret if the application set one.
