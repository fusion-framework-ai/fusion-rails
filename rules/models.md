---
paths: app/models/**, db/**
---

# Models

## Generate a model, never write its migration by hand

`bin/rails generate model` writes UUIDv7 primary and foreign keys, and takes `money` as a type. A migration written by hand must set the key types itself. (`active_record_extensions.md › UUIDv7 Primary Keys`)

```bash
# Good
bin/rails generate model LineItem invoice:references description:string price:money
```

```ruby
# BAD, DO NOT DO THIS: an integer key and a foreign key that does not match it
create_table :line_items do |t|
  t.references :invoice
end
```

## An amount of money is a money attribute

Declare `money`. It stores the amount and the currency in two columns, and reads them as one `Money` value. Never store an amount in a bare decimal or integer column. (`active_record_extensions.md › Money`)

```ruby
# Good
class LineItem < ApplicationRecord
  money :price, :tax
end

# BAD, DO NOT DO THIS
add_column :line_items, :price, :decimal
add_column :line_items, :price_in_pence, :integer
```

## Calculate with money values, not their columns

Add, subtract and multiply money with `+`, `-` and `*`, and total a collection with `sum(&:price)`. Never calculate with `price_amount`, and never write `sum(:price)`: there is no `price` column. Amounts in different currencies sum to a `Money::Sum`; convert it with `to_money`, giving the rates. (`active_record_extensions.md › Money Arithmetic`, `› Multi-currency Calculations`)

```ruby
# Good
line_item.price + line_item.tax
line_item.price * line_item.quantity
invoice.line_items.sum(&:price)

# BAD, DO NOT DO THIS
line_item.price_amount + line_item.tax_amount
invoice.line_items.sum(:price_amount)
```

## Every model an auto controller shows declares a policy

An auto controller refuses every action on a model without a policy. Declare who may see, create, edit and destroy its records. `policy everything: :anyone` opens a model to every signed-in user. `bin/rails fusion_policy:missing` lists the models without one. (`auto_controller.md › Authorization with a Policy`)

```ruby
# Good
class Invoice < ApplicationRecord
  policy everything: :member, destroyable_by: :admin
  has_auto_controller
end
```

## Declare a permission; never write one as a method

The policy defines `visible_to?`, `editable_by?` and the other checks, and the `for_user` scope. A permission of your own is a verb ending in `_by` in the policy. (`users_and_access_control.md › Declaring a Policy`, `› Custom Policy Permissions`)

```ruby
# Good
policy do
  visible_to :member
  approvable_by :manager
end

# BAD, DO NOT DO THIS
def can_approve?(user) = user.manager?
```

## Restrict a field in the policy, not in a view

`field` restricts who may read one attribute. It applies on every page, in the JSON, in search and in the change log, and a user who may not read a field cannot change it. (`users_and_access_control.md › Field Level Policy Checks`)

```ruby
# Good
policy do
  visible_to :manager, :owner
  field(:notes) { visible_to :manager }
end
```

```erb
<%# BAD, DO NOT DO THIS %>
<%= @salary_record.notes if Current.user.manager? %>
```

## A state change is a record under its parent

Record a state change, such as an approval or a closure, as a record, with a nested auto controller that only creates it. Never add a boolean and a custom action. (`auto_controller.md › Declaring a Nested Auto Controller`, `› Restricting a Nested Controller by Its Parent's State`)

```ruby
# Good
class Closure < ApplicationRecord
  belongs_to :invoice
  policy everything: :member
  has_nested_auto_controller Invoice, only: %i[ new create ], permit: []
end

# BAD, DO NOT DO THIS
add_column :invoices, :closed, :boolean
post "invoices/:id/close", to: "invoices#close"
```

## The change log is already there

Every model records its changes in `change_log`, with the user who made them. Do not add an audit table or an auditing gem. Declare `skip_change_tracking` on a model whose changes are not worth keeping. `update_column`, `update_all` and `delete` skip callbacks and record nothing, so use `update!` and `destroy`. (`active_record_extensions.md › Change Tracking`)

## Comments are already there

To let users comment on a model, include `Commentable`, and list the model in `has_nested_auto_controllers` in `app/models/comment.rb`. Do not add a notes or comments model. (`active_record_extensions.md › Comments`)

```ruby
# Good
class Invoice < ApplicationRecord
  include Commentable
end

# app/models/comment.rb
has_nested_auto_controllers for_parents: [ Invoice ], permit: [ :body ]
```

## Badge colors are a class method on the model

The auto views color every enum and badge from `self.status_color`. (`auto_controller.md › Enums Are Displayed as Filterable Badges`)

```ruby
# Good
def self.status_color(status)
  case status
  when "remitted" then :success
  when "canceled" then :error
  else :neutral
  end
end
```

## Name a secret column only when a page must show it

A column whose name Rails filters from its logs, such as `password_digest`, `token` or `api_key`, is left out of the auto pages, the form, the JSON and the search. Do not list one in `permit:` unless the person asked for it to be shown or set. (`auto_controller.md › Setting Permitted Attributes`)
