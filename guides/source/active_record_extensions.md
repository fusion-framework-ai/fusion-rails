# Active Record Extensions

Fusion extends Active Record: every model has a UUIDv7 primary key and a log of its changes, one line lets a model hold money or take comments, and a model can declare the states it passes through.

--------------------------------------------------------------------------------

## UUIDv7 Primary Keys

Every model has a UUIDv7 primary key, which sorts by the time the record was made. The model generator writes `uuid` primary and foreign keys, on PostgreSQL and SQLite alike.

If you write a migration by hand, set the type yourself:

```ruby
create_table :invoices, id: :uuid do |t|
  t.references :client, type: :uuid
end
```

Rows written with `insert_all`, `upsert_all`, `insert` or `upsert` get a UUIDv7 id as well, unless they carry their own. An `INSERT` run as raw SQL bypasses Active Record, so it must supply the id itself.

## Money

A money attribute stores an amount and its currency. The model generator takes `money` as a type: it writes both columns in the migration and the `money` declaration in the model:

```bash
$ bin/rails generate model LineItem description:string price:money tax:money
```

```ruby
# app/models/line_item.rb
class LineItem < ApplicationRecord
  money :price, :tax
end
```

Each money attribute is stored in two columns: `price_amount`, a `decimal(10, 2)`, and `price_currency`, a string. In a migration you write yourself, `t.money_with_currency` adds both, in `create_table` or `change_table`:

```ruby
# db/migrate/…_create_line_items.rb
create_table :line_items, id: :uuid do |t|
  t.string :description
  t.money_with_currency :price
  t.money_with_currency :tax
end
```

The `money` declaration reads and writes each pair of columns as one `Money` value:

```ruby
line_item = LineItem.create!(price: "£1,234.56", tax: "£246.91")
line_item.price          # => £1,234.56
line_item.price_amount   # => 1234.56
line_item.price_currency # => "GBP"
```

You can assign a number, such as `42.88`, which takes the default currency, or a string with a currency symbol or code, such as `"$42.88"` or `"CHF 42.88"`.

Auto Controller shows a money attribute as one field, which accepts the same values:

![Editing the price of a product: the field shows $149, EUR 160 is typed in its place, and the saved product shows €160](../assets/images/money_field.gif)

### Setting the Default Currency

The default currency is `"USD"`. Change it in the initializer:

```ruby
# config/initializers/money.rb
Money.default_currency = "GBP"
```

### Money Arithmetic

Amounts in one currency add, subtract, multiply by a number and compare. To total a collection, use `sum(&:price)`: there is no `price` column for `sum(:price)` to read:

```ruby
line_item.price + line_item.tax # => £1,481.47
line_item.price - line_item.tax # => £987.65
line_item.price * 3             # => £3,703.68
invoice.line_items.sum(&:price) # => £1,234.56
```

### Multi-currency Calculations

Adding money in different currencies gives a `Money::Sum`, with one total for each currency:

```ruby
total = invoice.line_items.sum(&:price)
total.to_s    # => "$15 and £20"
total.amounts # => { "USD" => 15, "GBP" => 20 }
```

To convert the sum to one currency, give `to_money` the target currency and the rates. Each rate is what one unit of that currency is worth in the target currency. Fusion doesn't fetch rates; you supply them.

```ruby
total.to_money(target_currency: "USD", rates: { "GBP" => "1.25" }) # => $40
```

Comparing amounts in different currencies raises `Money::CurrencyMismatchError`, so sorting by a money attribute fails when the currencies are mixed.

## Change Tracking

Every model records its changes, with nothing to declare: the installer adds `ChangeTrackable` to `ApplicationRecord`. Each create, update and destroy becomes a `Change`, holding the attributes before and after, the time, and `Current.user`. A change made in a job or the console has no user.

```ruby
invoice.update!(number: "INV-2")

invoice.change_log.first.record_changes
# => { "number" => ["INV-1", "INV-2"] }
```

Auto Controller shows the changes of a record in its Changes tab:

![The Changes tab of invoice INV-1041: its issue by jack@example.com, its approval by priya@example.com, and the totals set from its line items](../assets/images/change_log_tab.png)

To show the changes of a record on a page of your own:

```erb
<%= render @invoice.change_log %>
```

The change log respects [field level policy checks](users_and_access_control.md#field-level-policy-checks): a user who cannot read a field sees `[restricted]` in its place. An encrypted attribute stays encrypted in the log, and is shown decrypted to a user who may read it. An attribute Rails filters from its logs, such as a password digest or a token, is logged as `[FILTERED]`: the log shows that it changed, never its value. Email addresses are the exception, and stay in the log.

WARNING: Methods that skip callbacks record no change. These include `update_column`, `update_all` and `delete`.

### Disabling Change Tracking

To turn change tracking off for a model, declare `skip_change_tracking`:

```ruby
# app/models/session.rb
class Session < ApplicationRecord
  skip_change_tracking
end
```

## Policies

A policy on a model says who may see, create, edit and destroy its records. See [Policy based Access Control](users_and_access_control.md#policy-based-access-control).

## Comments

To let users comment on the records of a model, include `Commentable`, which gives it `comments`:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  include Commentable
end
```

```ruby
invoice.comments.create!(body: "Sent to the client.")
```

The author of a comment is `Current.user`.

Auto Controller shows the comments of a record in its Comments tab, as a conversation: oldest first, 20 to a page, with a box under them to add one. The author of a comment can edit or delete it in place, and an admin can delete it. For the tab to appear, uncomment the `has_nested_auto_controllers` line in `app/models/comment.rb`, and list the model in it:

```ruby
# app/models/comment.rb
has_nested_auto_controllers for_parents: [ Invoice ],
  permit: [ :body ]
```

To show the comments of a record on a page of your own:

```erb
<%= render @invoice.comments %>
```

## Lifecycles

A model whose states are records, such as an approval and an issuance, declares them as a lifecycle. Fusion works out the status from the records, so no column holds it and nothing sets it.

To declare a lifecycle, list the states in the order a record passes through them:

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_one :approval, dependent: :destroy
  has_one :issuance, dependent: :destroy
  has_one :remittance, dependent: :destroy
  has_one :cancellation, dependent: :destroy

  lifecycle do
    state :draft
    state :approved, record: :approval
    state :issued, record: :issuance
    state :remitted, record: :remittance
    state :canceled, record: :cancellation
  end
end
```

Every invoice starts in the first state. Each state after it names a `has_one` record, declared above `lifecycle`, that puts the invoice in that state. An invoice is in the last state in the list whose record exists, and each state is a scope of the invoices in it:

```ruby
invoice.status # => "draft"
invoice.create_approval!
invoice.status # => "approved"

Invoice.approved # the invoices approved and not yet issued
```

A model declares one lifecycle. `Invoice.lifecycle` returns it, and `Invoice.lifecycle.states` lists each state with its `name`, `record`, `from` and `color`.

### Refusing a State out of Order

To name the states a state follows, give it `from:`:

```ruby
lifecycle do
  state :draft
  state :approved, record: :approval, from: :draft
  state :issued, record: :issuance, from: :approved
  state :remitted, record: :remittance, from: :issued
  state :canceled, record: :cancellation, from: %i[ draft approved ]
end
```

Fusion then refuses a state record created while the invoice is in any other state:

```ruby
invoice.status # => "draft"
invoice.create_issuance!
# ActiveRecord::RecordInvalid: Validation failed: Invoice is draft. It can be issued only when it is approved.
```

The refusal is a validation on the state record, so it holds on a form, in a job and in the console. It locks the invoice's row until the state record is saved. Two requests at the same moment can't both enter a state from the same one.

`from:` names states listed above the state. A second record for a state with `from:` is refused too, and the first stays in place. A state with no `from:` follows any state.

### Declaring a State from a Condition

A state that no record marks, such as overdue, takes a condition. Give the condition twice: `if:` answers for one record, and `scope:` finds the same records in SQL.

```ruby
# app/models/invoice.rb
class Invoice < ApplicationRecord
  has_one :issuance, dependent: :destroy
  has_one :remittance, dependent: :destroy

  lifecycle do
    state :draft
    state :issued, record: :issuance, from: :draft
    state :overdue, if: :past_due?, scope: -> { where.associated(:issuance).where(due_on: ...Date.current) }
    state :remitted, record: :remittance, from: %i[ issued overdue ]
  end

  def past_due? = issuance.present? && due_on.past?
end
```

`if:` takes the name of a method or a lambda, as a callback does. The status reads `if:` and the scopes read `scope:`, so keep the two in step.

A condition takes its place in the list as a record does. A remitted invoice is past due too, and it stays remitted, because `remitted` is listed later.

An overdue invoice is no longer issued. A state that follows both names both in `from:`, as `remitted` does.

### Showing the Status on the Pages

To show the status on the index and the show page, name it in `key_attributes:`. To color its badge, give each state a `color:`:

```ruby
# app/models/invoice.rb
has_auto_controller key_attributes: [ :number, :client_id, :status ]

lifecycle do
  state :draft, color: :neutral
  state :approved, record: :approval, from: :draft, color: :warning
  state :issued, record: :issuance, from: :approved, color: :info
  state :remitted, record: :remittance, from: :issued, color: :success
  state :canceled, record: :cancellation, from: %i[ draft approved ], color: :error
end
```

Auto Controller shows the status as a badge, and gives the index a filter with a choice for each state. The colors are [those of an enum's badge](auto_controller.md#enums-are-displayed-as-filterable-badges), and a state with no color is `:info`. If the model also defines `status_color`, the model's method is used, and `super` in it returns the color of a state.

The index preloads the state records of its rows. The invoice's cache key includes its status, so a state record needs no `touch: true` to refresh a cached row or page.

To create a state record from the invoice's page, give it a [nested auto controller](auto_controller.md#declaring-a-nested-auto-controller) that only creates it:

```ruby
# app/models/invoice/issuance.rb
class Invoice::Issuance < ApplicationRecord
  belongs_to :invoice

  policy everything: :member

  has_nested_auto_controller Invoice, parent_scope: ->(invoices) { invoices.approved },
    only: %i[ new create ], permit: []
end
```

With `from:` alone, the form opens for any invoice and the record is refused when it is saved. `parent_scope:` answers 404 for an invoice that isn't approved. See [Restricting a Nested Controller by Its Parent's State](auto_controller.md#restricting-a-nested-controller-by-its-parents-state).

### Naming the Status

`lifecycle` names the status `status`. If the model has a column of that name, pass another:

```ruby
lifecycle :payment_state do
  state :unbilled
  state :due, record: :issuance
end
```
