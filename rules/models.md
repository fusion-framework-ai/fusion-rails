---
paths: app/models/**, db/**
---

# Models: Fusion rules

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

Record a state change, such as an approval or a closure, as a record, with a nested auto controller that only creates it. Never add a boolean and a custom action. The record's own callbacks carry the effects, such as an email, so creating it from the page and calling the model's method, such as `invoice.close`, behave alike. The parent's page has no tab for it: show the state through the parent's own attributes, such as its status, and put the button that creates it in the parent's `_additional_action_buttons.html.erb`. (`auto_controller.md › Declaring a Nested Auto Controller`, `› Restricting a Nested Controller by Its Parent's State`, `› Adding Buttons to the Show Page`)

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

## Classify an attribute that holds sensitive data

When an application names its classifications in `config.fusion_classification.treatments`, say on the model which attributes are of which, with `classify`. Use only the names the application has: do not add a name to the initializer, and ask when none fits. Do not hide a classified attribute from a page for being classified: who may read it is a field policy. (`active_record_extensions.md › Classifying Attributes`)

```ruby
# Good
class Supplier < ApplicationRecord
  classify :bank_bsb, :bank_account_number, as: :financial
  classify :bank_account_name, as: %i[ personal financial ]
end

# BAD, DO NOT DO THIS: a list of names kept away from the model
SENSITIVE_ATTRIBUTES = %i[ bank_bsb bank_account_number ]
```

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


# Models: Rails rules

## Ask the model to act; how it does it stays inside

A domain action is a method on the model, such as `invoice.issue`, called directly by controllers, jobs and other models. What the action does is the model's business: it may create a record, such as an `Invoice::Issuance`, update another, or send an email, and no caller does any of that itself. Never add a service object whose job is to orchestrate models. ([Jorge Manrubia, "Vanilla Rails is plenty", 37signals, 2022](https://dev.37signals.com/vanilla-rails-is-plenty/))

```ruby
# Good
class Invoice < ApplicationRecord
  include Issuable
end

# app/models/invoice/issuable.rb
module Invoice::Issuable
  extend ActiveSupport::Concern

  included do
    has_one :issuance, dependent: :destroy
  end

  def issue = create_issuance!
  def issued? = issuance.present?
end

# app/models/invoice/issuance.rb
class Invoice::Issuance < ApplicationRecord
  belongs_to :invoice
  after_create_commit { InvoiceMailer.with(invoice: invoice).issued.deliver_later }
end

# BAD, DO NOT DO THIS
class IssueInvoiceService
  def call(invoice)
    Invoice::Issuance.create!(invoice: invoice)
    InvoiceMailer.with(invoice: invoice).issued.deliver_later
  end
end
```

## Split a large model into concerns named for what it can do

Group a capability's associations, scopes and methods in a concern under the model's folder, named as an adjective: `Invoice::Approvable`, `Card::Closeable`. ([Rails API: ActiveSupport::Concern](https://api.rubyonrails.org/classes/ActiveSupport/Concern.html); [Fizzy's card concerns](https://github.com/basecamp/fizzy/tree/main/app/models/card))

```ruby
# Good
# app/models/invoice/approvable.rb
module Invoice::Approvable
  extend ActiveSupport::Concern

  included do
    has_many :approvals, dependent: :destroy
  end

  def approved? = approvals.any?
end
```

## Name a subclass in its parent's plural namespace, ending in the parent's name

A subclass in single table inheritance goes in `app/models/<parents>/`, and its name ends with its parent's name. The parent's own namespace holds its parts, such as its concerns and the records under it, so a subclass placed there reads as one more part. ([Rails Guides: Single Table Inheritance](https://guides.rubyonrails.org/association_basics.html#single-table-inheritance-sti))

```ruby
# Good
# app/models/requirements/bank_account_requirement.rb
class Requirements::BankAccountRequirement < Requirement
end

# BAD, DO NOT DO THIS
# app/models/requirement/bank_account.rb
class Requirement::BankAccount < Requirement
end
```

## Validate in the model

Validate data in the model, not in a controller or only in the database. Back a uniqueness validation with a unique index, which holds when two requests race. ([Rails Guides: Active Record Validations, "Alternate Ways to Validate"](https://guides.rubyonrails.org/active_record_validations.html#alternate-ways-to-validate))

```ruby
# Good
validates :number, presence: true, uniqueness: true
# and in the migration
add_index :invoices, :number, unique: true
```

## A fixed set of values is an enum, validated

Declare an enum with `validate: true`, so an unknown value is a validation error rather than an exception. Ask the enum with its predicate, `invoice.issued?`, not `invoice.status == "issued"`. ([Rails API: ActiveRecord::Enum](https://api.rubyonrails.org/classes/ActiveRecord/Enum.html))

```ruby
# Good
enum :status, { draft: "draft", issued: "issued", remitted: "remitted" }, default: :draft, validate: true

# BAD, DO NOT DO THIS
validates :status, inclusion: { in: %w[ draft issued remitted ] }
```

## Compute when you save, not when you show

Work out a total, a summary or a sort order when the record is written, and store it, so a page can paginate, sort in the database and be cached. Use a counter cache for a count. ([DHH on Fizzy: "All this manipulation has to happen when you save, not when you present"](https://github.com/basecamp/fizzy/pull/108#discussion_r1807520092), [and on the same pull request](https://github.com/basecamp/fizzy/pull/108#discussion_r1807519623), [counters](https://github.com/basecamp/fizzy/pull/108#discussion_r1807528532), [caching](https://github.com/basecamp/fizzy/pull/108#discussion_r1807552539), [a sort code at write time](https://github.com/basecamp/fizzy/pull/124#discussion_r1818288170), [a stored summary](https://github.com/basecamp/fizzy/pull/124#discussion_r1818297065); [Rails API: counter caches](https://api.rubyonrails.org/classes/ActiveRecord/CounterCache/ClassMethods.html))

```ruby
# Good
class LineItem < ApplicationRecord
  belongs_to :invoice, counter_cache: true
  after_save { invoice.update!(price_after_tax: invoice.line_items.sum(&:price)) }
end

# BAD, DO NOT DO THIS: summed for every row of every page
def price_after_tax = line_items.sum(&:price)
```

## A state is a record, not a boolean

Record a state such as closed or approved as a record that belongs to the thing it describes. It keeps who and when, and scopes with `joins` and `where.missing`. ([Fizzy: Card::Closeable](https://github.com/basecamp/fizzy/blob/main/app/models/card/closeable.rb))

```ruby
# Good
has_one :closure, dependent: :destroy
scope :closed, -> { joins(:closure) }
scope :open, -> { where.missing(:closure) }

# BAD, DO NOT DO THIS
add_column :invoices, :closed, :boolean
```

## Callbacks set the record's own attributes; outside effects wait for the commit

In a `before_` callback, assign the record's attributes; never call `update` or `save` on the record inside its own callback. Send an email, enqueue a job or touch anything outside the database in an `after_commit` callback, so nothing happens for a change that rolls back. ([Rails Guides: Active Record Callbacks, "Registering Callbacks"](https://guides.rubyonrails.org/active_record_callbacks.html#registering-callbacks-to-fire-on-life-cycle-events), ["Transaction Callbacks"](https://guides.rubyonrails.org/active_record_callbacks.html#transaction-callbacks))

```ruby
# Good
before_save { self.number = number.strip.upcase }
after_create_commit { InvoiceMailer.with(invoice: self).issued.deliver_later }

# BAD, DO NOT DO THIS
after_save { update(number: number.upcase) }
after_create { InvoiceMailer.with(invoice: self).issued.deliver_later }
```

## Touch the parent when its page or index row shows its children

When a parent's page or index row shows a count or a total of its children, declare the child's `belongs_to` with `touch: true`. A change to a child then updates the parent's `updated_at`, which the parent's cached row and `ETag` are keyed on. Do not touch a parent that shows nothing of its children. ([Rails Guides: Active Record Associations, "touch"](https://guides.rubyonrails.org/association_basics.html#touch))

```ruby
# Good
belongs_to :invoice, counter_cache: true, touch: true
```

## Read one column of a relation with `pluck`

On a relation, read the values of one column with `pluck`, which selects only that column. ([Rails Guides: Active Record Query Interface, "pluck"](https://guides.rubyonrails.org/active_record_querying.html#pluck))

```ruby
# Good
invoice.line_items.pluck(:description)

# BAD, DO NOT DO THIS
invoice.line_items.map(&:description)
```

## Forward an attribute with `delegate`

To expose an associated record's attribute, declare `delegate`. Never write a method that only calls the association. ([Rails API: Module#delegate](https://api.rubyonrails.org/classes/Module.html#method-i-delegate))

```ruby
# Good
delegate :name, to: :client, prefix: true

# BAD, DO NOT DO THIS
def client_name = client.name
```
