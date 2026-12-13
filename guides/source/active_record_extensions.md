# Active Record Extensions

Fusion extends Active Record: every model has a UUIDv7 primary key and a log of its changes, and one line lets a model hold money, take comments or classify its attributes.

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

## Classifying Attributes

An application names its kinds of data, and says what is done with each. Set the names and their treatments in an initializer:

```ruby
# config/initializers/fusion_classification.rb
Rails.application.config.fusion_classification.treatments = {
  personal: :mask,
  financial: :mask,
  internal: :keep
}
```

The names are the application's own: one application has `personal`, `health` and `financial`, and another has `sensitive` and `confidential`. No name ranks above another. The treatments are Fusion's, and there are two: `:mask` replaces the value wherever a reader of the classification writes it out, and `:keep` leaves it as it is. Any other treatment stops the application from starting.

A model says which of its attributes are of which classification, with `classify`:

```ruby
# app/models/supplier.rb
class Supplier < ApplicationRecord
  classify :abn, as: :internal
  classify :bank_bsb, :bank_account_number, as: :financial
  classify :bank_account_name, as: %i[ personal financial ]
end
```

An attribute can be of several classifications, because kinds of data overlap. A classification the initializer does not name raises an `ArgumentError` when the model loads, so a misspelled classification cannot leave an attribute unclassified. The attribute's own name is not checked. A subclass inherits its parent's classifications. `classify` is read from the models in `app/models`, which Fusion loads when the application boots: a model in an engine or a gem is known only once it is loaded.

To read what a model declared, call `classified_attributes`. To ask what is done with an attribute, call `FusionClassification.treatment_of`:

```ruby
Supplier.classified_attributes
# => { abn: [:internal], bank_bsb: [:financial], bank_account_number: [:financial], bank_account_name: [:personal, :financial] }

FusionClassification.treatment_of(:bank_bsb)       # => :mask
FusionClassification.treatment_of(:abn)            # => :keep
FusionClassification.treatment_of(:created_at)     # => nil
FusionClassification.attributes_treated(:mask)     # => [:bank_bsb, :bank_account_number, :bank_account_name]
```

The treatment is by the attribute's name, across every model: where a value is written out, such as in the message of an error, only its name is known. An attribute is masked when any of its classifications is masked in any model.

A classification changes nothing in Fusion's own pages. The auto views show, take and search a classified attribute as before, and the change log records it. Who may read an attribute is a [field level policy check](users_and_access_control.md#field-level-policy-checks). A classification is for the code that writes data somewhere else, such as a record of the application's errors.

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
