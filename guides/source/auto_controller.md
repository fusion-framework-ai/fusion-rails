# Auto Controller

Declare `has_auto_controller` on a model, and Fusion provides its controller, its pages and their search. Replace any part that does not fit.

--------------------------------------------------------------------------------

## Auto Controlling Models

### Declaring a Model as Auto Controlled

Declare `has_auto_controller` in the model:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller
end
```

Fusion draws the routes and defines `InvoicesController`, with the seven actions of a Rails resource at `/invoices`. Invoices appears in the sidebar. The pages read the columns, enums and associations from the model, so a new column appears on the show page and the form without a change to any view.

![Creating and editing an invoice: the index, the New Invoice button, the form with a number and a client, the new invoice's page, the Edit button, an issue date added, and the Changes tab showing the edit](../assets/images/auto_controller_pages.gif)

The show page has a tab for each `has_many` association the user may view. Every record has a Changes tab, its history from [Change Tracking](active_record_extensions.md#change-tracking). [The Default Show Page](#the-default-show-page) describes each tab.

### Declaring a Nested Auto Controller

To give a model pages under its parent, declare `has_nested_auto_controller`:

```ruby
# app/models/line_item.rb
class LineItem < ApplicationRecord
  belongs_to :invoice

  has_nested_auto_controller Invoice
end
```

With `has_many :line_items` on `Invoice`, the invoice's show page gets a Line items tab, with a table, a search bar and a New button. The tab lists, searches and creates only that invoice's line items. Saving a line item returns to the invoice. Line items get no sidebar entry.

The form has no field for the invoice, because the URL decides it, and the tab's table has no Invoice column unless `key_attributes:` names it. To move a line item to another invoice, give line items a top-level controller as well, where the invoice is a field like any other.

![The Line items tab of invoice INV-1041: a search bar, the New line item button, and a table of three line items with their quantity, unit price, price and tax](../assets/images/auto_child_tab.png)

Fusion defines `Invoices::LineItemsController`, with its routes at `/invoices/:invoice_id/line_items`.

A line item means nothing outside its invoice, so it can be defined inside it, as `Invoice::LineItem`, with its table named `invoice_line_items`. Fusion names it relative to the invoice, so the nesting doesn't name the invoice twice. The routes are at `/invoices/:invoice_id/line_items`, the route helpers are `invoice_line_items_path` and `invoice_line_item_path`, and the form posts `params[:line_item]`. The partials are in `app/views/invoice/line_items/`.

If a nested controller's `only:` leaves out `index`, its child has no tab on the parent's page, because there is no list to show. An approval or a closure is such a child. The parent's own attributes show it, such as the parent's status or an `approved_by` method, and a button on the parent's page creates it, as [Adding Buttons to the Show Page](#adding-buttons-to-the-show-page) shows.

`has_nested_auto_controller` takes every option of `has_auto_controller`, and two of its own. [Restricting a Nested Controller by Its Parent's State](#restricting-a-nested-controller-by-its-parents-state) describes them.

#### Declaring Nested Auto Controllers Under Several Parents

To nest a polymorphic model under several parents, list them in `has_nested_auto_controllers`:

```ruby
# app/models/comment.rb
class Comment < ApplicationRecord
  belongs_to :commentable, polymorphic: true

  has_nested_auto_controllers for_parents: [ Invoice, Project ]
end
```

Fusion defines `Invoices::CommentsController` and `Projects::CommentsController`. Each invoice and each project gets a Comments tab with its own comments. Options given to `has_nested_auto_controllers` apply under every parent.

### Declaring Several Auto Controllers for One Model

To give a model a second set of pages, declare `has_auto_controller` again with `controller_name:`. Each declaration takes its own [options](#options):

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller sidebar: { icon: "banknotes", group: "Billing" }
  has_auto_controller controller_name: "DraftInvoicesController", name: "Draft invoice",
    scope: -> { Invoice.draft }, only: %i[index show],
    key_attributes: [ :number, :client_id, :created_at ], sidebar: { icon: "clock", group: "Billing" }
end
```

The sidebar gets a Draft invoices entry. Its pages, at `/draft_invoices`, list and show only draft invoices.

![The Draft invoices page: Draft invoices selected in the sidebar under Billing, below Invoices, and a table of the two draft invoices, INV-1043 for Northwind Traders and INV-1044 for Acme Widgets, with their number, client and created at](../assets/images/auto_draft_invoices.png)

## The Default Auto Views

### The Default Index Page

The index page lists the records in a table, under a search bar and a New button. The table has a column for each attribute.

![The index of invoices: a New Invoice button, a search bar, an All Statuses filter, and a table with a column for each attribute of the five invoices, among them the number, the client, the status as a badge and the dates](../assets/images/auto_index_table.png)

#### Searching the Index

The search bar finds the records whose `string` or `text` columns contain every word typed, ignoring case. The table updates as the user types. To search an association's columns too, name the association in [`includes:`](#options).

![The index of invoices with inv-1043 in the search bar, and the one invoice INV-1043 in the table](../assets/images/auto_index_search.png)

#### Filtering by an Enum

Each enum on the model gets a filter beside the search bar, with a choice for each value.

![The index of invoices filtered by status: the filter open with Draft ticked among All Statuses, Approved, Issued, Remitted, Refunded and Canceled, and the two draft invoices in the table](../assets/images/auto_index_filter.png)

#### Switching Between the Table and Cards

The buttons at the right of the search bar switch the index between the table and cards. The cards show the same attributes as the table.

![The same index as cards, one for each invoice, each listing the invoice's attributes](../assets/images/auto_index_cards.png)

### The Default Show Page

The show page lists the record's attributes in a panel. Below it, the collapsed System Information panel holds the id and the timestamps. Below that is a tab for each `has_many` association the user may [view](#authorization-with-a-policy). The Changes tab comes from [Change Tracking](active_record_extensions.md#change-tracking), and the Comments tab from [Comments](active_record_extensions.md#comments).

![The show page of invoice INV-1041: its attributes in a panel, the collapsed System Information panel, and a tab for each association, with Changes open on the invoice's history: issued by jack@example.com, approved by priya@example.com](../assets/images/auto_show.png)

### The Default Form for a New or an Edited Record

The form has a field for each attribute, chosen by the attribute's type:

* An enum gets a select.
* A date gets a date field.
* A `text` column gets a text area.
* A `belongs_to` gets a select of the associated records, or a [typeahead](#picking-a-record-with-a-typeahead) when `typeahead_belongs_to:` names it.
* A polymorphic `belongs_to` gets a typeahead over every model it can point at.
* A [money](active_record_extensions.md#money) attribute gets one field that takes the amount with its currency.

![The edit form of invoice INV-1041: a text field for the number, a select of clients, a select for the status, date fields for the dates, and money fields for the prices](../assets/images/auto_edit_form.png)

When the model declares [field groups](#setting-field-groups), the form uses them.

## Configuring the Auto Views

### Setting Key Attributes

Name the attributes that matter most in `key_attributes:`. The index shows only those as columns. The show page shows them under the heading, and lists every attribute on a Details tab:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller key_attributes: [ :number, :client_id, :status, :price_after_tax ]
end
```

![The index of invoices with four columns: Number, Client, Status and Price after tax](../assets/images/auto_key_attributes_index.png)

![The show page of invoice INV-1041: the number, the client, the status and the price after tax under the heading, and the Details tab open with every attribute](../assets/images/auto_show_key_attributes.png)

The show page's heading, the breadcrumbs and the global search show each record's `name` attribute or method. Without one, the heading shows the model's display name, such as Invoice, and the breadcrumbs and the global search show the display name and the record's id.

### Setting Field Groups

To divide the Details tab and the form into groups, list the groups in `field_groups:`. Each group has a heading, and its attributes appear in the order given:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller key_attributes: [ :number, :client_id, :status, :price_after_tax ],
    field_groups: {
      invoice: [ :number, :client_id, :status ],
      amounts: [ :price_before_tax, :total_tax, :price_after_tax ],
      dates: [ :issued_on, :due_on, :remitted_on, :refunded_on, :canceled_on ]
    }
end
```

![The Details tab of invoice INV-1041 divided into the groups Invoice, Amounts and Dates](../assets/images/auto_show_details.png)

### Setting the Sidebar Entry

`sidebar:` sets the icon and the group of the model's sidebar entry. The icon is a [Heroicon](https://heroicons.com) name. Entries with the same group appear together under its heading. `sidebar: false` leaves the model out:

```ruby
has_auto_controller
has_auto_controller sidebar: { icon: "banknotes", group: "Billing" }
has_auto_controller sidebar: false
```

![The sidebar with each of the three declarations, labeled Default, Grouped with Icon and Removed: Invoices above the Billing group, and selected; Invoices inside the Billing group, above Clients, with a banknotes icon, and selected; and no Invoices entry, with Clients selected](../assets/images/auto_sidebar.png)

Without `sidebar:`, the entry sits above the groups, with the default icon. Its label is the plural of the model's [display name](#setting-the-model-display-name). A user who may not [view](#authorization-with-a-policy) the model does not see its entry.

### Enums Are Displayed as Filterable Badges

Each enum value appears as a badge on the index, the show page and the [cards](#switching-between-the-table-and-cards). The index gets a filter for each enum, with a choice for each value:

![The All Statuses filter open beside the Status column: Draft and Approved badges in black, Issued in blue and Remitted in green](../assets/images/auto_enum_filter.png)

To color the badges, define `status_color` on the model. It receives the value and returns a daisyUI color: `:neutral`, `:primary`, `:secondary`, `:accent`, `:info`, `:success`, `:warning` or `:error`. The one method colors every enum and badge on the model. Without it, every badge is `:info`.

```ruby
# app/models/invoice.rb
def self.status_color(status)
  case status
  when "remitted" then :success
  when "issued" then :info
  when "canceled", "refunded" then :error
  else :neutral
  end
end
```

### Showing Methods as Badges

`key_attributes:` can name a method as well as a column. To show a method's value as a badge, name it in `render_as_badge:`. `status_color` colors it too:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller key_attributes: [ :number, :client_id, :status, :payment_state ],
    render_as_badge: [ :payment_state ]

  def payment_state
    if remitted? then "paid"
    elsif overdue? then "overdue"
    elsif issued? then "due"
    else "unbilled"
    end
  end

  def self.status_color(status)
    case status
    when "remitted", "paid" then :success
    when "issued", "due" then :info
    when "canceled", "refunded", "overdue" then :error
    else :neutral
    end
  end
end
```

![The index of invoices with a Payment State column of badges: Unbilled in black, Due in blue, Paid in green and Overdue in red](../assets/images/auto_method_badge.png)

A method has no column, so the index cannot filter or search by it.

### Setting the Model Display Name

`name:` sets the name the pages use for the model, in the singular:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller name: "Bill"
end
```

The sidebar, the index heading, the breadcrumbs and the search results say Bills. The buttons say New Bill and Create Bill. The controller is still `InvoicesController`, at `/invoices`. To change the controller and its URLs too, set [`controller_name:`](#setting-the-path-and-the-controller-name).

![The index with name: "Bill": the sidebar entry, the heading and the breadcrumbs say Bills, the button says New Bill, and the search bar says Search bills](../assets/images/auto_name.png)

### Setting the Path and the Controller Name

`path:` changes the URL and nothing else:

```ruby
has_auto_controller name: "Bill", path: "bills"
```

The pages are at `/bills`. The controller is still `InvoicesController`, and the route helpers are still `invoices_path` and `invoice_path`.

`controller_name:` names the controller class, and the routes and their helpers follow it:

```ruby
has_auto_controller name: "Bill", controller_name: "BillsController"
```

The controller is `BillsController`, the pages are at `/bills`, and the route helpers are `bills_path` and `bill_path`.

### Setting the Label of the Submit Button

`submit_label:` replaces Create Invoice and Update Invoice on the form's submit button:

```ruby
has_auto_controller submit_label: "Save invoice"
```

### Redirecting After a Save

`after_save_redirect_to:` sets the page the user sees after a create or an update:

* `:show`, the record's page. This is the default.
* `:index`, the index.
* `:parent`, the parent record's page. This is the default of a [nested controller](#declaring-a-nested-auto-controller).
* A lambda, which receives the saved record and returns the record whose page to show.

### Picking a Record with a Typeahead

A `belongs_to` is a select of the records the user may see. With a thousand clients that is a list nobody can scan, so name the association in `typeahead_belongs_to:`:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  belongs_to :client

  has_auto_controller typeahead_belongs_to: [ :client ]
end
```

The client field becomes a text input. On focus it lists the first 20 clients the user may see, in order of their names, and it narrows as the user types. The search matches the same columns as the Clients index and the global search. Arrow keys move through the list, Enter chooses, Escape closes, and the button at the right of the field clears the choice. The New button beside the field opens the same dialog as beside a select, and the created client is chosen.

A polymorphic `belongs_to` is always a typeahead. It searches every model that declares the other side, such as `has_many :comments, as: :commentable`, and lists the results under each model's name. The chosen record's class is written to the type column with its id. A request that sends a class the association cannot point at is answered 400.

The typeahead, the select and the New button follow the user's policy:

* The list holds only the records the user may see.
* When the user may not view the model at all, the form has no field for it.
* When the record's current parent is one the user may not see, the show page and the index show it as `[restricted]`, and the JSON reads its key and its reference as `null`. The form says the record belongs to one they may not see and has no field for it, so saving keeps it.
* The New button appears only when the model has an auto controller that creates, and the user may create.

### Global Search

To add a model to the global search in the navbar, set `searchable: true`:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller searchable: true
end
```

As the user types, the results show up to five records of each searchable model. The See all results link leads to a page with up to 25 of each.

The global search matches the same columns as [the index's search bar](#searching-the-index). It skips a column that a [field level policy check](users_and_access_control.md#field-level-policy-checks) withholds from the user.

If a key attribute shows an associated record, such as the client, name the association in `includes:`. The index then loads the clients in one query. The index's search bar and the global search match the client's columns too:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  belongs_to :client

  has_auto_controller key_attributes: [ :number, :client_id, :status ],
    includes: [ :client ],
    searchable: true
end
```

![The global search with "acme" typed in it, and the three invoices of Acme Widgets in the results, above a See all results link](../assets/images/auto_global_search.png)

## Extending the Auto Views

Replace any auto view, one partial or one page at a time, with a file of the same name in the controller's folder, such as `app/views/invoices/`. Build it from the [Auto View Components](#auto-view-components), so it looks like every other page.

### Replacing the Rows of the Index

To replace the table and the [cards](#switching-between-the-table-and-cards) of an index, add a partial named after the model. It takes the place of `_table` and `_cards`:

```ruby
# app/models/product.rb
class Product < ApplicationRecord
  money :price
  has_one_attached :photo

  has_auto_controller sidebar: { icon: "shopping-bag", group: "Catalog" }
end
```

```erb
<%# app/views/products/_product.html.erb %>
<%= card title: product.name, url: product_path(product), image: product.photo do %>
  <p><%= product.price %></p>
<% end %>
```

The index renders the partial once for each record, with the record as a local named after the model. It keeps the search bar and the pagination.

![The index of products: Products selected under Catalog in the sidebar, a search bar, and a card for each product with its photo, its name and its price](../assets/images/auto_index_photo_cards.png)

A parent's `has_many` tab renders the same partial, so the records look the same there as on their own index.

### Replacing a Tab

To draw a model's tab on its parents' show pages yourself, add a `_tab` partial to the model's folder. It replaces the tab's heading, its New button and its list, and has the parent record as `parent`:

```erb
<%# app/views/line_items/_tab.html.erb %>
<h3 class="font-bold text-lg mb-3">Line items</h3>
<%= render parent.line_items %>
```

The comment generator uses one to show a record's comments as a conversation.

### Replacing a Partial

The pages are built from these partials:

![The index of invoices with its partials outlined: _global_search in the navbar, _breadcrumbs, _search_bar, and the table, which is _table or _cards](../assets/images/auto_partials_index.png)

![The show page of an invoice with its partials outlined: _breadcrumbs, _additional_action_buttons before the Edit button, _details, _system_info, and _tabs with a _child_tab for each collection](../assets/images/auto_partials_show.png)

![The edit form of an invoice with its partials outlined: _breadcrumbs, _form, and a _form_panel for each field group inside it](../assets/images/auto_partials_form.png)

Each partial receives the locals in the table. It can also use the helpers of the auto views: `resource` is the record on the page, `resources` the records of the index, and `controller_model` the model.

| Partial | Locals | What it renders |
|---|---|---|
| `_global_search` | none | The search box in the navbar |
| `_breadcrumbs` | `crumbs` | The breadcrumbs of a page |
| `_search_bar` | `model`, `filter_url` | The search bar, the enum filters and the view buttons of the index |
| `_table` | `model`, `records`, `column_names`, `parent` | The table of the index |
| `_cards` | `model`, `records`, `column_names`, `parent` | The cards of the index |
| `_additional_action_buttons` | none | The buttons before Edit and Delete |
| `_details` | `attribute_names`, `cols`, `heading` | One group of attributes on the show page |
| `_system_info` | none | The System Information panel of the show page |
| `_tabs` | `only:`, optional | The tabs of the show page. `only:` picks the associations and their order |
| `_child_tab` | `association` | A has_many tab of the show page |
| `_form` | none; the record is `resource` | The form of the new and edit pages |
| `_form_panel` | `form`, `attribute_names`, `heading` | One group of fields on the form |

This partial replaces the System Information panel with one line:

```erb
<%# app/views/invoices/_system_info.html.erb %>
<p class="text-sm text-base-content/60">Created <%= time_ago_in_words(resource.created_at) %> ago.</p>
```

### Changing the Layout, the Navbar, the Sidebar and the Logo

`fusion new` writes the layout, the navbar and the sidebar into the application. To change them, edit these files:

* `app/views/layouts/auto.html.erb`, the layout of every auto view.
* `app/views/layouts/_navbar.html.erb`, the navbar. `navbar/_logo.html.erb` holds the logo and the application's name at its left, and `navbar/_user.html.erb` the user menu at its right.
* `app/views/layouts/_sidebar.html.erb`, the sidebar.
* `app/views/shared/_logo.html.erb`, the logo itself, rendered by the navbar and the sign-in pages. [Styling the Application](new_app.md#styling-the-application) shows how to replace it.

On a small screen, the `sidebar` controller opens and closes the sidebar, and `navbar-search` opens the search box. Their `data-` attributes are in `auto.html.erb`, `_navbar.html.erb` and `_sidebar.html.erb`. Keep them when you change the markup.

### Adding Buttons to the Show Page

To add a button before Edit and Delete, put it in `app/views/invoices/_additional_action_buttons.html.erb`. `resource` is the record on the page:

```erb
<%# app/views/invoices/_additional_action_buttons.html.erb %>
<% if resource.approved? %>
  <%= button "Issue", url: invoice_issuances_path(resource), method: :post, variant: :primary, size: :sm %>
<% elsif resource.draft? %>
  <%= badge "Requires approval", color: :warning %>
<% end %>
```

![The heading of an approved invoice's show page, with an Issue button before the Edit button](../assets/images/auto_extra_button.png)

### Replacing a Page

To replace a whole page, add a view named after the action, such as `app/views/invoices/show.html.erb`. The controller assigns `@invoice` on the show and edit pages, and `@invoices` on the index. The view can render any auto partial, such as the breadcrumbs and the tabs:

```erb
<%# app/views/invoices/show.html.erb %>
<%= render "breadcrumbs", crumbs: show_breadcrumbs %>
<div class="flex justify-end gap-2 mb-4"><%= render "additional_action_buttons" %></div>
<article class="panel max-w-4xl px-12 py-12 text-sm">
  <%= render "invoices/heading", invoice: @invoice %>
  <%= render "invoices/billing", invoice: @invoice %>
  <%= render "invoices/line_items", invoice: @invoice %>
  <%= render "invoices/payment_details", invoice: @invoice %>
</article>
<%= render "tabs", only: %i[change_log approvals reissuances] %>
```

![Side by side. Left, labeled Auto controller default: the auto controller's show page, with the number, status and price after tax as key attributes, its tabs, and its details in the groups Invoice, Amounts and Dates. Right, labeled Custom show.html.erb: the same invoice laid out as an invoice, with YourCo's address, the number and an Issued badge, Bill to Acme Widgets, the issue and due dates, the amount due, the line items, the totals before and after tax, the payment details, and four tabs underneath](../assets/images/progressive_extension_show.png)

## Locking Down an Auto Controller

### Scoping the Records to a User or an Account

`scope:` limits the records the controller reads and writes. It takes a lambda, which runs on each request. When the lambda returns a record, the controller works with that record's collection of the model, so `-> { Current.user }` means `Current.user.projects`. When it returns a relation, the controller works with that relation:

```ruby
# app/models/project.rb
class Project < ApplicationRecord
  belongs_to :user

  has_auto_controller scope: -> { Current.user },
    ignore_belongs_to: [ :user ]
end
```

Here the controller reads and writes `Current.user.projects`. `ignore_belongs_to:` leaves the user off the form, so a request cannot move a project to another user.

### Setting Permitted Attributes

`permit:` names the attributes the form accepts. Without it, the form accepts every column except those that hold secrets. A column whose name `config.filter_parameters` filters from the logs, such as `password_digest`, `token` or `api_key`, is left out of the pages, the form, the JSON and the search. Email addresses are the exception. To show or accept one, name it in `permit:`:

```ruby
has_auto_controller permit: [ :number, :client_id, :status ]
```

![The edit form of invoice INV-1041 with three fields: Number, Client and Status](../assets/images/auto_permit_form.png)

### Limiting the Actions

`only:` limits the controller's actions, as `resources only:` does in `config/routes.rb`. The router draws only those routes, and the pages hide the buttons of the rest:

```ruby
has_auto_controller only: %i[index show]
```

### Authorization with a Policy

The auto controller applies the model's policy to every page. Declare the policy as a block:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  policy do
    visible_to :member
    creatable_by :member
    editable_by :member
    destroyable_by :admin
  end
end
```

Or declare it inline:

```ruby
policy visible_to: :member, creatable_by: :member, editable_by: :member, destroyable_by: :admin
```

Or give every verb the same check, and name the one that differs:

```ruby
policy everything: :member, destroyable_by: :admin
```

A model without a policy is refused on every page. `policy everything: :anyone` opens it to every signed-in user.

The index shows only the records the user may see. The pages hide the buttons of the actions the user may not take: with this policy, a member sees no Delete button. A new or edited record is checked with the values submitted, so a user who may edit only their own records cannot give one to someone else. A select or a typeahead lists only the records the user may see, and the global search finds only those. A record whose parent the user may not see shows the parent as `[restricted]`.

A field the user may not read shows as `[restricted]` on the show page, the index and the [change log](active_record_extensions.md#change-tracking). The form leaves it out:

```ruby
# app/models/client.rb
class Client < ApplicationRecord
  policy visible_to: :member, editable_by: :member do
    field(:address) { visible_to :admin }
  end
end
```

![The show page of the client Acme Widgets seen by a member: the name, and the address shown as [restricted]](../assets/images/auto_restricted_field.png)

A request the policy refuses gets the Not authorized page:

![The Not authorized page: the heading, the sentence "You don't have permission to do that.", and a Back to home button](../assets/images/auto_forbidden.png)

For more information, see [Policy based Access Control](users_and_access_control.md#policy-based-access-control).

### Custom Policy Permissions

A permission of your own is a verb ending in `_by`, declared in the policy beside the others:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  policy do
    visible_to :member
    editable_by :member
    issuable_by :member
    approvable_by :admin
  end
end
```

A nested auto controller enforces the parent's verb with `authorized_by_parent:`. Here a member may issue an invoice:

```ruby
# app/models/issuance.rb
class Issuance < ApplicationRecord
  belongs_to :invoice

  has_nested_auto_controller Invoice, authorized_by_parent: :issuable_by,
    only: %i[new create], permit: [], submit_label: "Issue"
end
```

A user the verb refuses gets the Not authorized page, on the form and when it is submitted. For more information, see [Custom Policy Permissions](users_and_access_control.md#custom-policy-permissions).

### Custom Roles

A role is a value of the `role` enum on `User`. To add one, add it to the enum and to `role_hierarchy`, which says which roles include which:

```ruby
# app/models/user/role.rb
enum :role, { admin: "admin", manager: "manager", member: "member", readonly: "readonly" }, default: :member, prefix: true
role_hierarchy admin: %i[manager], manager: %i[member], member: %i[readonly]
```

A policy then names the role like any other: `approvable_by :manager` lets managers and administrators approve. For more information, see [Roles](users_and_access_control.md#roles), and [Creating Derived Policy Roles](users_and_access_control.md#creating-derived-policy-roles) for a role worked out from the user.

### Restricting a Nested Controller by Its Parent's State

Some actions are open only in some states of the parent: a remittance, a payment, is recorded only against an issued invoice. `parent_scope:` limits the nested controller to invoices in that state, and `authorized_by_parent:` to users the invoice's policy allows:

```ruby
# app/models/remittance.rb
class Remittance < ApplicationRecord
  belongs_to :invoice
  belongs_to :user, default: -> { Current.user }

  has_nested_auto_controller Invoice,
    parent_scope: ->(invoices) { invoices.issued }, authorized_by_parent: :remittable_by,
    only: %i[new create], permit: [ :note ], submit_label: "Record payment"

  after_create_commit { invoice.update!(status: :remitted, remitted_on: Date.current) }
end
```

`parent_scope:` receives the invoices and returns those the controller works with. For any other invoice, the payment form's URL answers 404.

`authorized_by_parent:` names a verb of the invoice's policy. A user the verb refuses gets the Not authorized page, both on the form and on submitting it.

After the form is saved, the user is back on the invoice, and the invoice is remitted. A remittance has no tab on the invoice, so a Record payment button on the invoice's page opens the form.

## Making a Regular Controller Auto Viewable

When an action must do more than save a record, write a Rails controller and keep the auto views. Include `AutoController::AutoViewable` and declare `has_auto_views`. It takes the model and the options of `has_auto_controller`, and `permit:` sets the form's fields. Each action assigns its record or records to an instance variable named after the model, such as `@approval` or `@approvals`, and the auto views render them.

Approving an invoice is such an action. Approvals are listed together from the sidebar, but each is made under its invoice, and `create` approves through the invoice's own `approve_by!`, which also emails the decision to the accounts team. An auto controller is either top-level or nested, and saves the record it builds:

```ruby
# app/controllers/approvals_controller.rb
class ApprovalsController < ApplicationController
  include AutoController::AutoViewable, FusionPolicy::Authorizable

  has_auto_views model: Approval,
    key_attributes: [ :invoice_id, :note, :created_at ],
    permit: [ :note ], submit_label: "Approve",
    only: [ :index ], sidebar: { icon: "check-badge", group: "Billing" }

  before_action :set_invoice, except: :index

  def index
    @approvals = AutoController.search_in_scope(Approval,
      authorized_scope(Approval.includes(:invoice).order(created_at: :desc)), params[:q])
  end

  def new
    @approval = @invoice.approvals.build
  end

  def create
    @invoice.approve_by!(Current.user, params.expect(approval: [ :note ]))
    redirect_to invoice_path(@invoice), notice: "#{@invoice.number} was approved."
  end

  private
    def set_invoice
      @invoice = Invoice.draft.find(params[:invoice_id])
      authorize!(@invoice, action: :approvable)
    end
end
```

`approve_by!` lives in the invoice's `Approvable` concern:

```ruby
# app/models/invoice/approvable.rb
def approve_by!(user, attributes = {})
  approvals.create!(attributes.merge(user: user)).tap do |approval|
    InvoiceMailer.with(approval: approval).approved.deliver_later
  end
end
```

The routes are yours to draw. The index stands on its own, and an approval is made under its invoice:

```ruby
# config/routes.rb
resources :approvals, only: [ :index ]
resources :invoices, only: [] do
  resource :approval, only: [ :new, :create ], controller: "approvals"
end
```

`only:` names the actions the auto views offer buttons for, and it draws no routes. `new` and `create` still exist, but the index offers no New button, because a new approval needs its invoice.

![The Approvals index, reached from the Approvals entry under Billing in the sidebar: a search bar and a table of approvals with the invoice, the note and the time. There is no New button](../assets/images/auto_views_controller.png)

`authorize!(@invoice, action: :approvable)` checks the invoice's [`approvable_by`](users_and_access_control.md#custom-policy-permissions). `AutoController.search_in_scope` applies the search bar's query, `params[:q]`, as an auto controller does. Where the model has an enum, the index also shows a dropdown for it. Pass the scope through `AutoController.filter_in_scope(Approval, scope, params)` as well, or choosing a value changes nothing.

When the auto views do not fit, write a Rails controller with views of its own, built from the [Auto View Components](#auto-view-components).

## Auto View Components

The auto views are built from a set of view helpers. Build your own views, and the partials you replace, from the same helpers, so they look like every other page. Each helper takes its colors from the [theme](new_app.md#styling-the-application).

| Helper | Renders | Options |
|---|---|---|
| `button` | A link, a form or a `<button>` | `url:` makes it a link. `url:` with `method:` makes it a form. Also `variant:`, `size:`, `icon:` and `type:`. Other options go to the tag. A block replaces the label |
| `badge` | A small colored label | `color:` and `size:` |
| `card` | A box with a title and a body | `title:`, `image:`, and `url:`, which makes the whole card a link |
| `section` | A title above a panel | The title |
| `field` | An input with a `<label>` above it | `label:`, and `for:`, the id of the input the label names |
| `table` | A table | `columns:` is the header row. The block gives the rows |
| `alert_box` | A message with `role="alert"` | `type:` and `icon:` |
| `breadcrumbs` | The breadcrumbs of a page | Pairs of label and URL. The last pair is the page itself, with `nil` for its URL |
| `pagination_nav` | Previous and Next links | A hash with `:current_page`, `:has_prev` and `:has_next`. In an auto view, `pagination` is that hash |
| `tab_button` | One tab of a set of tabs | `label:` and `badge:` |
| `icon` | A [Heroicon](https://heroicons.com), in the text color of its parent | `size:` and `variant:` |
| `sidebar_item` | One entry of the sidebar | `label:`, `url:`, `icon:`, a Heroicon name, and `active:` |
| `relative_time` | A time as "3 hours ago", with the date and time on hover | The time. It is in `app/helpers/application_helper.rb`, which Fusion writes |
| `markdown_to_html` | Markdown as HTML. Raw HTML in the text is removed, and only safe links are kept | The text |

The options take these values:

* `variant:` of `button` is one or more of `:primary`, `:secondary`, `:accent`, `:neutral`, `:ghost`, `:outline`, `:error`, `:success`, `:warning` and `:info`.
* `color:` of `badge` is `:neutral`, `:primary`, `:secondary`, `:accent`, `:info`, `:success`, `:warning` or `:error`.
* `type:` of `alert_box` is `:info`, `:success`, `:warning` or `:error`.
* `size:` is `:xs`, `:sm`, `:md` or `:lg`.
* `variant:` of `icon` is `:outline` or `:solid`.
* `icon:` of `button` and `alert_box` is not a Heroicon. It names a partial in `app/views/auto/icons/`: `alert`, `back`, `check`, `cube`, `edit`, `plus`, `success` or `trash`. To add one, add a partial there that renders one `<svg>` with its width and height set.

```erb
<%= button "Save", variant: :primary, icon: "check", type: "submit" %>
<%= button "Cancel", url: invoices_path, variant: :ghost %>
<%= button "Delete", url: invoice_path(invoice), method: :delete, variant: [ :outline, :error ] %>

<%= badge "Remitted", color: :success %>
<%= badge invoice.status.humanize, color: status_color(Invoice, invoice.status) %>

<%= card title: invoice.number, url: invoice_path(invoice) do %>
  <p class="text-sm text-base-content/70"><%= invoice.client.name %></p>
<% end %>

<%= section "Line items" do %>
  <%= table columns: [ "Description", "Price" ] do %>
    <% invoice.line_items.each do |line_item| %>
      <tr><th class="font-medium"><%= line_item.description %></th><td><%= line_item.price %></td></tr>
    <% end %>
  <% end %>
<% end %>

<%= field label: "Number", for: form.field_id(:number) do %>
  <%= form.text_field :number, class: "input w-full" %>
<% end %>

<%= alert_box "Sent to the client.", type: :success, icon: "success" %>
<%= breadcrumbs [ [ "Home", root_path ], [ "Invoices", invoices_path ], [ invoice.number, nil ] ] %>
<%= pagination_nav(pagination) %>

<%= icon "banknotes" %>
<%= icon "banknotes", variant: :solid, size: :lg %>
<%= sidebar_item label: "Invoices", url: invoices_path, icon: "banknotes", active: true %>
```

`status_color(Invoice, invoice.status)` colors a badge as the auto views do: it uses the model's [`status_color`](#enums-are-displayed-as-filterable-badges), and falls back to `:info`.

In development, `/design_system` shows the theme's colors and most of these helpers, with the code and the options of each, in any of the themes.

### Stimulus Controllers

Fusion comes with Stimulus controllers. Four are for your own views: `tabs`, `clipboard`, `row-link` and `fit-text`.

Tabs use the `tabs` Stimulus controller, which comes with Fusion. They are an element with `data-controller="tabs"`. It holds a `tab_button` for each tab inside a `role="tablist"` element, and a panel for each tab with `data-tabs-target="panel"` and the class `hidden`, which the controller removes from the open panel. The first button opens the first panel. A panel's id, without `tab-`, names the tab in the URL, so `?tab=line-items` opens that tab:

```erb
<div data-controller="tabs">
  <div class="border-b border-base-300 mb-4">
    <div class="flex flex-wrap gap-1 -mb-px" role="tablist">
      <%= tab_button label: "Line items", badge: invoice.line_items.count %>
      <%= tab_button label: "Payment details" %>
    </div>
  </div>
  <div id="tab-line-items" data-tabs-target="panel" class="hidden"><%= render "invoices/line_items", invoice: invoice %></div>
  <div id="tab-payment-details" data-tabs-target="panel" class="hidden"><%= render "invoices/payment_details", invoice: invoice %></div>
</div>
```

`clipboard` copies its `text` value when its `copy` action runs:

```erb
<%= button "Copy reference", variant: :ghost, size: :xs, data: { controller: "clipboard",
      clipboard_text_value: invoice.payment_reference, action: "clipboard#copy" } %>
```

`row-link` opens its `url` when the element is clicked, as each row of an index does. A click on a link or a button inside the element goes to that link or button instead. The block of `table` writes the rows, so a row of your own table opens its record this way:

```erb
<%= table columns: [ "Number", "Client" ] do %>
  <% invoices.each do |invoice| %>
    <tr class="hover:bg-highlight cursor-pointer" data-controller="row-link"
        data-row-link-url-value="<%= invoice_path(invoice) %>" data-action="click->row-link#visit">
      <td><%= invoice.number %></td>
      <td><%= link_to invoice.client.name, client_path(invoice.client) %></td>
    </tr>
  <% end %>
<% end %>
```

`fit-text` keeps a line of text on one line, shrinking it until it fits its parent, but never below 10 pixels. Card titles use it:

```erb
<h2 class="text-2xl font-bold" data-controller="fit-text"><%= invoice.client.name %></h2>
```

The other controllers come with the auto views and the layout, and your views need nothing from them. `search`, `fusion-global-search` and `nested-new` belong to the auto views. `toast` fades out the flash notice after two and a half seconds. `sidebar` and `navbar-search` belong to the layout; see [Changing the Layout, the Navbar, the Sidebar and the Logo](#changing-the-layout-the-navbar-the-sidebar-and-the-logo).

## Auto API

An auto controller can serve its model as an API, on the same routes as its pages. `api: :simple` serves plain JSON, and `api: :jsonapi` serves [JSON:API](#jsonapi) documents. We recommend `api: :simple`, because any client can read and write plain JSON without a JSON:API library. Choose `api: :jsonapi` only when a client needs JSON:API. A client of either signs in with an access token, and the model's pages do not change. Declare the API on the model:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller key_attributes: [ :number, :client_id, :status, :price_after_tax ],
    includes: [ :client ], api: :simple
end
```

To ask for JSON, add `.json` to the path or send `Accept: application/json`:

```bash
$ curl -H "Authorization: Bearer $TOKEN" "https://app.example.com/invoices.json?q=acme"
```

```json
[
  {
    "id": "01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05",
    "type": "Invoice",
    "number": "INV-1041",
    "client_id": "01a10bde-615b-7d36-b371-9181112a72c6",
    "status": "issued",
    "price_after_tax": { "amount": "130.9", "currency": "USD" },
    "client": {
      "id": "01a10bde-615b-7d36-b371-9181112a72c6",
      "name": "Acme Widgets",
      "url": "https://app.example.com/clients/01a10bde-615b-7d36-b371-9181112a72c6"
    },
    "url": "https://app.example.com/invoices/01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05",
    "created_at": "2026-10-05T15:54:46.926Z",
    "updated_at": "2026-10-07T09:11:26.725Z",
    "remittances_url": "https://app.example.com/invoices/01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05/remittances",
    "cancelations_url": "https://app.example.com/invoices/01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05/cancelations",
    "refunds_url": "https://app.example.com/invoices/01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05/refunds",
    "reissuances_url": "https://app.example.com/invoices/01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05/reissuances"
  }
]
```

`index`, `show`, `create`, `update` and `destroy` respond with JSON. A JSON request to `new` or `edit`, or to any action of a model without `api:`, gets a 406 response. A [nested auto controller](#declaring-a-nested-auto-controller) serves an API only when its own declaration has `api:`.

### Signing In with an Access Token

A user issues an access token on the Access tokens page, at `/user/access_tokens`:

1. Click New token.
2. Name the token for the client that will use it, and choose Read or Read and write. Choose Read and write for an MCP client: a Read token gets a 401 response at `/mcp`.
3. Click Create token, and copy the token. The page shows it only once.

![The Access tokens page after a token is created: a green panel saying "Copy your new token now. It is not shown again.", the token, and how to send it, above a table of the user's tokens, each with a Revoke button](../assets/images/auto_api_access_token.png)

The client sends the token in every request as `Authorization: Bearer <token>`. A Read token may send `GET` and `HEAD`. A Read and write token may also send `POST`, `PATCH`, `PUT` and `DELETE`. A write request with a Read token, or a request with a revoked token, gets a 401 response. To revoke a token, click Revoke beside it. The Access tokens page serves HTML only, so a client with a token cannot issue or revoke tokens.

Fusion reads the token only on a JSON request. When a JSON request carries a token, `Current.user` is the token's user, and Fusion ignores the session cookie. When it carries none, the session cookie signs it in, so a Stimulus controller can fetch the same URLs without a token. A JSON request signed in by its session must send the authenticity token, or it gets a 422 response. These rules hold for every JSON request, including `format.json` in a controller of your own.

### Signing a Client In with OAuth

A client that supports OAuth needs no token from the user. That is so for a client of the JSON API and for an [MCP client](#connecting-a-client), such as Claude. The client opens the application in the user's browser, and the user signs in if they are not signed in. A page then names the client and the account, and shows the address the browser returns to. When the user clicks **Authorize**, the application issues an access token to the client.

The token is one of the user's access tokens, named for the client. It is a Read and write token, and it does not expire, so the application issues no refresh token. It appears on the Access tokens page, and the user revokes it there to disconnect the client.

The sign-in follows OAuth 2.1 with PKCE, as the [MCP authorization specification](https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization) requires:

* A client names itself by the URL of its client ID metadata document. Nobody registers a client.
* The browser returns only to an address that the client's document lists. A client on the user's own machine, such as Claude Code, receives its sign-in at `localhost`.
* The code that the browser carries back works once, for five minutes, and only for the client that began the sign-in.

A client must name itself by a [client ID metadata document](https://datatracker.ietf.org/doc/draft-ietf-oauth-client-id-metadata-document/). The application registers no client and issues no client secret, so a client that expects a `client_id` and a `client_secret` from the application cannot sign in. The document is JSON that the client's author serves at an HTTPS URL with a path, and that URL is the client's `client_id`:

```json
{
  "client_id": "https://reports.example.com/oauth/client-metadata.json",
  "client_name": "Monthly Reports",
  "redirect_uris": [ "https://reports.example.com/oauth/callback" ]
}
```

The application fetches the document when the user opens the authorization page, and again when the user clicks **Authorize**. It refuses the client, on a page that says so, when:

* the document cannot be fetched, or its host has a private address;
* the document's `client_id` is not the URL it was fetched from;
* the document has no `client_name` or no `redirect_uris`;
* the address the client asks the browser to return to is not in `redirect_uris`. An HTTPS address must match one exactly. An address at `localhost` matches whatever its port.

A client finds where to sign a user in from the application itself. A JSON request with no token gets a 401 response whose `WWW-Authenticate` header names a document under `/.well-known/oauth-protected-resource`. That document names the application as the authorization server, and `/.well-known/oauth-authorization-server` gives the two addresses: `/user/oauth/new`, where the client sends the browser, and `/user/oauth/access_token`, where it exchanges the code for the token.

### The Default Response for a Record

Each record in a response holds its key attributes, a reference to each record it belongs to, and a URL for each of its collections. A response never lists a collection's records: the client follows its URL.

* `type` is the record's class.
* The attributes are those in `key_attributes:`, or the permitted attributes when there are none. A method in `key_attributes:` is an attribute like any other.
* Each `belongs_to` adds a reference to the related record, with its `id`, `name` and `url`. A polymorphic reference also has the `type` that the type column stores.
* Each `has_many` that has a nested auto controller adds a `<collection>_url`.
* A [money](active_record_extensions.md#money) attribute is an object, with the amount as a string, so a client cannot round it.
* An attribute that a [field level policy check](users_and_access_control.md#field-level-policy-checks) withholds from the user is `null`. So are the foreign key and the reference of a related record that the user may not see.
* A record from a nested controller leaves out its parent's foreign key, because the URL already names the parent, unless `key_attributes:` lists it.

### Creating and Updating a Record

Send the attributes as a JSON body, flat or under the model's key. These two requests create the same invoice:

```bash
$ curl -X POST -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
     -d '{"number":"INV-1050","client_id":"01a10bde-615b-7d36-b371-9181112a72c6","status":"draft"}' \
     https://app.example.com/invoices.json
$ curl -X POST -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
     -d '{"invoice":{"number":"INV-1050","client_id":"01a10bde-615b-7d36-b371-9181112a72c6","status":"draft"}}' \
     https://app.example.com/invoices.json
```

Fusion writes only the attributes that `permit:` names, as the form does. A money attribute is sent as one string, such as `"price_before_tax": "USD 250"`.

A create gets a 201 response with the record and a `Location` header. An update gets a 200 response with the record, and a destroy a 204 response with no body. When a record does not save, the response is 422, with each attribute's errors:

```json
{ "number": [ "can't be blank" ] }
```

### Paging, Searching and Filtering the Index

The index takes the parameters of [its search bar](#searching-the-index): `q` searches, and an enum filters by its name, such as `status=issued`. Each response holds 20 records. When there are more, its `Link` header gives the next page, with the same search and filter:

```bash
$ curl -i -H "Authorization: Bearer $TOKEN" "https://app.example.com/invoices.json?q=northwind&status=issued"
HTTP/1.1 200 OK
link: <https://app.example.com/invoices.json?page=2&q=northwind&status=issued>; rel="next"
```

A client follows the `Link` header until a response has none.

### Status Codes

* `200`: for a read or an update.
* `201`: for a create, with a `Location` header.
* `204`: for a destroy.
* `304`: for a `show` that has not changed. See [Conditional Requests](#conditional-requests).
* `400`: for a body that is not JSON, or a value under the model's key that is not an object.
* `401`: for no token, an unknown or revoked token, or a Read token on a write.
* `403`: the model's policy does not let the user see or change the collection or the record. The body is `{ "error": "You don't have permission to do that." }`.
* `404`: for no record with that `id` in the controller's [scope](#scoping-the-records-to-a-user-or-an-account).
* `406`: for a model without `api:`, or the `new` or `edit` action.
* `422`: the record did not save, and the body holds its errors, or a session request had no authenticity token.

### Replacing the JSON Templates

Fusion finds the JSON templates as it finds the views, so a template in the controller's folder replaces the gem's:

* `_invoice.json.jbuilder` replaces each record, in the index and the show.
* `show.json.jbuilder` replaces the response from `show`, `create` and `update`.
* `index.json.jbuilder` replaces the response from `index`.

Each template reads the record as `invoice` and as `record`.

```ruby
# app/views/invoices/_invoice.json.jbuilder
json.id invoice.id
json.number invoice.number
json.client invoice.client.name
json.total invoice.price_after_tax.to_s
json.url invoice_url(invoice)
```

[Every controller of `Invoice`](#declaring-several-auto-controllers-for-one-model) uses `app/views/invoices/_invoice.json.jbuilder`. With [`scoped_views: true`](#options), a controller uses its own folder instead, so `Admin::InvoicesController` uses `app/views/admin/invoices/_invoice.json.jbuilder`.

### Conditional Requests

A `show` response has an `ETag` header. When a client sends that value back in `If-None-Match`, and nothing has changed, the response is 304. The `ETag` changes when any of these change:

* the record;
* a record it references;
* the user;
* the records in one of its collections.

WARNING: The `ETag` does not change when the template changes. After an edit to `_invoice.json.jbuilder`, a client with an old `ETag` gets a 304 response until the record changes.

### JSON:API

Use `api: :jsonapi` when a client expects [JSON:API](https://jsonapi.org/format/) 1.1, such as a client built on a JSON:API library. The controller answers `index`, `show`, `create`, `update` and `destroy`, with the same access tokens, policy, field level policy checks and status codes as `api: :simple`:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller key_attributes: [ :number, :client_id, :status, :price_after_tax ], api: :jsonapi
end
```

The client sets `Accept: application/vnd.api+json` on every request, and sends each request body with the same `Content-Type`:

```bash
$ curl -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.api+json" "https://app.example.com/invoices/01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05?include=client"
```

```json
{
  "data": {
    "type": "invoices",
    "id": "01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05",
    "attributes": {
      "number": "INV-1041",
      "status": "issued",
      "price_after_tax": { "amount": "130.9", "currency": "USD" },
      "created_at": "2026-10-05T15:54:46.926Z",
      "updated_at": "2026-10-07T09:11:26.725Z"
    },
    "relationships": {
      "client": {
        "data": { "type": "clients", "id": "01a10bde-615b-7d36-b371-9181112a72c6" },
        "links": { "related": "https://app.example.com/clients/01a10bde-615b-7d36-b371-9181112a72c6" }
      },
      "remittances": {
        "links": { "related": "https://app.example.com/invoices/01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05/remittances" }
      }
    },
    "links": { "self": "https://app.example.com/invoices/01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05" }
  },
  "included": [
    {
      "type": "clients",
      "id": "01a10bde-615b-7d36-b371-9181112a72c6",
      "attributes": { "name": "Acme Widgets" },
      "links": { "self": "https://app.example.com/clients/01a10bde-615b-7d36-b371-9181112a72c6" }
    }
  ],
  "links": { "self": "https://app.example.com/invoices/01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05?include=client" },
  "jsonapi": { "version": "1.1" }
}
```

Each record is a resource object, as JSON:API names it:

* `type` is the model's plural route name, such as `invoices`.
* `attributes` holds the record's attributes, as in the [default response](#the-default-response-for-a-record), but without the foreign keys.
* `relationships` holds each `belongs_to` as the related record's `type` and `id`. When the relationship is empty, or the user may not see the related record, its `data` is `null`.
* `relationships` also holds each `has_many` that has a nested auto controller, with a link to its records.

The index takes these query parameters:

* `filter[q]` searches the index, and `filter[status]=issued` filters it by an enum.
* `page[number]` selects a page. Each page holds 20 records. The response's `links` give the `first` page, and the `prev` and `next` pages when they exist.
* `fields[invoices]=number,status` returns only the fields named.
* `include=client` adds the related clients to `included`, each one once. A record can include only a `belongs_to` that its response shows.

`show` takes `fields` and `include` too. Any other parameter, including `sort`, gets a 400 response.

To create a record, send its `type` and `attributes`, and set each `belongs_to` under `relationships`:

```bash
$ curl -X POST -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/vnd.api+json" -H "Accept: application/vnd.api+json" \
     -d '{"data":{"type":"invoices","attributes":{"number":"INV-1050","status":"draft"},"relationships":{"client":{"data":{"type":"clients","id":"01a10bde-615b-7d36-b371-9181112a72c6"}}}}}' \
     https://app.example.com/invoices
```

To update a record, send its `type`, its `id` and the attributes to change. An attribute that you do not send keeps its value.

These requests get an error response:

* A create that sends an `id` gets 403, because Fusion assigns the `id`.
* A `type` that does not match the endpoint, or an `id` that does not match the URL, gets 409.
* A request body in another media type gets 415. So does `application/vnd.api+json` with a parameter other than `profile`, such as `ext`.
* An `Accept` header that asks for `application/vnd.api+json` only with such a parameter gets 406.

Every error response holds JSON:API error objects, each with `status`, `title` and `detail`. When a record does not save, each error names the invalid field in `source.pointer`:

```json
{
  "errors": [
    { "status": "422", "title": "Invalid number", "detail": "Number can't be blank", "source": { "pointer": "/data/attributes/number" } }
  ],
  "jsonapi": { "version": "1.1" }
}
```

A controller serves one style. To serve a model in both styles, give it a second auto controller with the other style. To replace a document, put your own `index.jsonapi.jbuilder` or `show.jsonapi.jbuilder` in the controller's folder, as you would [replace the JSON templates](#replacing-the-json-templates).

## Auto MCP

An auto controller can offer its actions to an MCP client, such as Claude, so a user connects an assistant of their own to the application's records. Declare which actions on the model:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_auto_controller key_attributes: [ :number, :client_id, :status, :price_after_tax ],
    mcp: :read_only
end
```

A client can now find and show the invoices that its user can see. `mcp:` takes one of four values:

* `:read_only` offers `index` and `show`.
* `:read_write` offers `index`, `show`, `create`, `update` and `destroy`.
* `:write_only` offers `create` and `update`.
* `{ only: %i[ index show destroy ] }` offers the actions it names. It takes `index`, `show`, `create`, `update` and `destroy`.

We recommend `:read_only`. An action that writes saves the record at once, as the user, with no form for the user to check first. Offer `create`, `update` and `destroy` only for a model where that is acceptable.

WARNING: `mcp:` offers an action only when the controller has it. With `has_auto_controller only: %i[ index show ], mcp: :read_write`, a client is offered `index` and `show`. An action that `mcp: { only: }` names and the controller does not have stops the application from starting.

An action a model offers with `mcp:` also answers a JSON request, as with `api: :simple`, because an MCP call is that request. A model can declare `mcp:`, `api:` or both. A [nested auto controller](#declaring-a-nested-auto-controller) offers its actions only when its own declaration has `mcp:`:

```ruby
# app/models/invoice/line_item.rb
class Invoice::LineItem < ApplicationRecord
  has_nested_auto_controller Invoice, mcp: :read_only
end
```

### The Actions a Client Is Offered

The application serves MCP at `/mcp`. A client is offered the five actions, and names the model by `resource`, which is the name of its Rails route:

| Action | Arguments |
|---|---|
| `index` | `resource`, `query`, `page` |
| `show` | `resource`, `id` |
| `create` | `resource`, `attributes` |
| `update` | `resource`, `id`, `attributes` |
| `destroy` | `resource`, `id` |

Each action lists the resources that offer it, such as `invoices`. A nested resource has the name of its nested route, such as `invoice_line_items`, and also takes `parent_id`, the id of the invoice.

A call runs the auto controller's own action, as a request to the [Auto API](#auto-api) does:

* The [scope](#scoping-the-records-to-a-user-or-an-account) limits the records, and `parent_scope:` and `authorized_by_parent:` apply to a nested resource.
* The model's [policy](users_and_access_control.md) decides what the user may see, create, edit and destroy.
* A [field level policy check](users_and_access_control.md#field-level-policy-checks) withholds an attribute from a user who may not read it.
* `create` and `update` write only the attributes that `permit:` names.

The answer is [the default response for a record](#the-default-response-for-a-record). `index` answers one page of records, with the number of the next page when there is one:

```json
{
  "records": [
    {
      "id": "01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05",
      "type": "Invoice",
      "number": "INV-1041",
      "status": "issued",
      "url": "https://app.example.com/invoices/01a10cc6-550d-7beb-b6e0-7c0d6a8d6f05"
    }
  ],
  "next_page": 2
}
```

A client is not told a model's attributes. It reads them from a record that `show` answers, and names them the same way in `attributes`.

A call that fails answers an error that the client can read, and changes nothing:

* When the policy refuses the user, the error is `{ "error": "You don't have permission to do that." }`.
* When there is no record with that `id` in the controller's scope, the error is `{ "error": "There is no such record, or you may not see it." }`.
* When the record does not save, the error holds each attribute's errors, as in `{ "errors": { "number": [ "can't be blank" ] } }`.

### Connecting a Client

A client signs in with one of the user's [access tokens](#signing-in-with-an-access-token), so it acts as that user and can do what the user can. The token must be a Read and write token, because every MCP message is a `POST`.

A client that supports OAuth needs only the address. The user [signs it in from the browser](#signing-a-client-in-with-oauth). In Claude Code:

```bash
$ claude mcp add --transport http invoicing https://app.example.com/mcp
```

A client that does not support OAuth sends a token that the user issued on the Access tokens page:

```bash
$ claude mcp add --transport http invoicing https://app.example.com/mcp \
    --header "Authorization: Bearer <token>"
```

To disconnect a client, the user revokes its token on the Access tokens page.

## Options

`has_auto_controller`, `has_nested_auto_controller` and `has_nested_auto_controllers` take these options.

<div class="table-wrapper">
<table class="options">
<thead><tr><th>Option</th><th>Default</th><th>What it does</th></tr></thead>
<tbody>
<tr><td><code>key_attributes</code></td><td><code>[]</code></td><td>The columns of the index, and the attributes under the heading of the show page. Empty shows every attribute.
<pre lang="ruby">has_auto_controller key_attributes: [ :number, :status ]</pre></td></tr>
<tr><td><code>field_groups</code></td><td><code>nil</code></td><td>A hash of <code>group: [ attributes ]</code> that divides the form and the Details tab into groups.
<pre lang="ruby">has_auto_controller field_groups: {
  invoice: [ :number, :client_id, :status ],
  dates: [ :issued_on, :due_on ]
}</pre></td></tr>
<tr><td><code>permit</code></td><td>From the columns</td><td>The attributes the form takes. <code>[]</code> gives a form with no fields. A trailing hash names nested attributes.
<pre lang="ruby">has_auto_controller permit: [ :number, :client_id, :status ]</pre></td></tr>
<tr><td><code>render_as_badge</code></td><td><code>[]</code></td><td>The attributes to show as a badge. An enum is a badge without it.
<pre lang="ruby">has_auto_controller key_attributes: [ :number, :payment_state ],
  render_as_badge: [ :payment_state ]</pre></td></tr>
<tr><td><code>name</code></td><td>From the model</td><td>The name in the sidebar, the headings, the breadcrumbs and the flash messages.
<pre lang="ruby">has_auto_controller name: "Bill"</pre></td></tr>
<tr><td><code>submit_label</code></td><td>Create or Update, and the name</td><td>The label of the submit button.
<pre lang="ruby">has_nested_auto_controller Invoice,
  submit_label: "Record payment"</pre></td></tr>
<tr><td><code>sidebar</code></td><td><code>true</code></td><td><code>true</code>, <code>false</code>, or the icon and group of the entry. A nested controller has no entry.
<pre lang="ruby">has_auto_controller sidebar: {
  icon: "banknotes", group: "Billing"
}</pre></td></tr>
<tr><td><code>searchable</code></td><td><code>false</code></td><td><code>true</code> adds the model to the global search.
<pre lang="ruby">has_auto_controller searchable: true</pre></td></tr>
<tr><td><code>includes</code></td><td><code>[]</code></td><td>The associations the index loads with the records. The searches match their columns too.
<pre lang="ruby">has_auto_controller key_attributes: [ :number, :client_id ],
  includes: [ :client ]</pre></td></tr>
<tr><td><code>scope</code></td><td><code>nil</code></td><td>A lambda that returns the relation, or the record that holds the collection.
<pre lang="ruby">has_auto_controller scope: -&gt; { Current.user }</pre></td></tr>
<tr><td><code>only</code></td><td>All seven actions</td><td>The actions, as <code>resources only:</code> takes them. The pages hide the buttons of the others.
<pre lang="ruby">has_auto_controller only: %i[ index show ]</pre></td></tr>
<tr><td><code>after_save_redirect_to</code></td><td><code>:show</code>, or <code>:parent</code> if nested</td><td>The page after a save: <code>:show</code>, <code>:index</code>, <code>:parent</code>, or a lambda that returns the record to show.
<pre lang="ruby">has_auto_controller after_save_redirect_to: :index</pre></td></tr>
<tr><td><code>allow_unauthenticated</code></td><td><code>[]</code></td><td>The actions that need no sign-in.
<pre lang="ruby">has_auto_controller allow_unauthenticated: %i[ index show ]</pre></td></tr>
<tr><td><code>ignore_has_many</code></td><td><code>[]</code></td><td>The collections to leave out of the tabs.
<pre lang="ruby">has_auto_controller ignore_has_many: [ :ledger_entries ]</pre></td></tr>
<tr><td><code>ignore_belongs_to</code></td><td><code>[]</code></td><td>The associations to leave out of the form.
<pre lang="ruby">has_auto_controller scope: -&gt; { Current.user },
  ignore_belongs_to: [ :user ]</pre></td></tr>
<tr><td><code>typeahead_belongs_to</code></td><td><code>[]</code></td><td>The associations picked with a typeahead instead of a select. A polymorphic <code>belongs_to</code> is a typeahead without being named. See <a href="#picking-a-record-with-a-typeahead">Picking a Record with a Typeahead</a>.
<pre lang="ruby">has_auto_controller typeahead_belongs_to: [ :client ]</pre></td></tr>
<tr><td><code>authorized_by_parent</code></td><td><code>nil</code></td><td>The verb of the parent's policy that a nested controller checks before each action.
<pre lang="ruby">has_nested_auto_controller Invoice,
  authorized_by_parent: :issuable_by</pre></td></tr>
<tr><td><code>parent_scope</code></td><td><code>nil</code></td><td>For a nested controller, a lambda that receives the parent model and returns the parents it works with. Any other parent gets 404.
<pre lang="ruby">has_nested_auto_controller Invoice,
  parent_scope: -&gt;(invoices) { invoices.issued }</pre></td></tr>
<tr><td><code>controller_name</code></td><td>From the model</td><td>The class of the controller, for a second controller of the same model. The routes take their name from it.
<pre lang="ruby">has_auto_controller controller_name: "DraftInvoicesController",
  scope: -&gt; { Invoice.draft }</pre></td></tr>
<tr><td><code>path</code></td><td>From the model</td><td>The path of the routes.
<pre lang="ruby">has_auto_controller path: "bills"</pre></td></tr>
<tr><td><code>scoped_views</code></td><td><code>false</code></td><td><code>true</code> makes the controller look for the record partial in its own folder, not in the model's.
<pre lang="ruby">has_auto_controller controller_name: "DraftInvoicesController",
  scoped_views: true
# app/views/draft_invoices/_invoice.html.erb</pre></td></tr>
<tr><td><code>include_concerns</code></td><td><code>[]</code></td><td>Modules to include in the controller.
<pre lang="ruby">has_auto_controller include_concerns: [ Auditable ]</pre></td></tr>
<tr><td><code>layout</code></td><td><code>"auto"</code></td><td>The layout of the pages.
<pre lang="ruby">has_auto_controller layout: "print"</pre></td></tr>
<tr><td><code>api</code></td><td><code>nil</code></td><td><code>:simple</code> gives the model a REST API, and <code>:jsonapi</code> a JSON:API one. See <a href="#auto-api">Auto API</a>.
<pre lang="ruby">has_auto_controller api: :simple</pre></td></tr>
<tr><td><code>mcp</code></td><td><code>nil</code></td><td>The actions offered to an MCP client: <code>:read_only</code>, <code>:read_write</code>, <code>:write_only</code> or <code>{ only: [ ... ] }</code>. See <a href="#auto-mcp">Auto MCP</a>.
<pre lang="ruby">has_auto_controller mcp: :read_only</pre></td></tr>
</tbody>
</table>
</div>
