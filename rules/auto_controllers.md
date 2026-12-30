---
paths: app/models/**, app/controllers/**, config/routes.rb
---

# Auto controllers: Fusion rules

## Declare the pages on the model; never write their controller, views or routes

`has_auto_controller` gives a model the seven actions of a Rails resource, their routes, the pages, the form, search and a sidebar entry. The pages read the columns, enums and associations, so a new column appears without a change to any view. Do not add a controller, views or `resources` for a model that has one. (`auto_controller.md › Declaring a Model as Auto Controlled`)

```ruby
# Good
class Invoice < ApplicationRecord
  policy everything: :member
  has_auto_controller
end
```

```ruby
# BAD, DO NOT DO THIS
class InvoicesController < ApplicationController
  def index = @invoices = Invoice.all
end
# config/routes.rb
resources :invoices
```

## A child's pages sit under its parent

`has_nested_auto_controller`, naming the parent, gives the child a tab on the parent's page and routes under it, and saving returns to the parent. If `only:` leaves out `index`, the child has no tab. (`auto_controller.md › Declaring a Nested Auto Controller`)

```ruby
# Good
class LineItem < ApplicationRecord
  belongs_to :invoice
  has_nested_auto_controller Invoice
end
```

## Limit what a controller does with its options

Choose the options before writing any code:

- `only:` limits the actions and their routes. (`auto_controller.md › Limiting the Actions`)
- `permit:` names the attributes the form accepts, and `permit: []` accepts none. (`auto_controller.md › Setting Permitted Attributes`)
- `scope:` limits the records to the signed-in user's or an account's. (`auto_controller.md › Scoping the Records to a User or an Account`)
- `parent_scope:` and `authorized_by_parent:` open a nested action only in some states of the parent, or to some users. (`auto_controller.md › Restricting a Nested Controller by Its Parent's State`)

```ruby
# Good: a payment is recorded only against an issued invoice, by users its policy allows
class Remittance < ApplicationRecord
  belongs_to :invoice
  has_nested_auto_controller Invoice,
    parent_scope: ->(invoices) { invoices.issued }, authorized_by_parent: :remittable_by,
    only: %i[ new create ], permit: [ :note ]
end
```

## Shape the pages with options, not views

- `key_attributes:` chooses the index columns and the attributes under the heading. (`auto_controller.md › Setting Key Attributes`)
- `field_groups:` divides the Details tab and the form. (`auto_controller.md › Setting Field Groups`)
- `sidebar:` sets the icon and group, and `sidebar: false` leaves the model out. (`auto_controller.md › Setting the Sidebar Entry`)
- `searchable: true` adds the model to the global search. (`auto_controller.md › Global Search`)
- `includes:` loads an association shown in a key attribute, and searches its columns. (`auto_controller.md › Global Search`)
- `api: :simple` gives the model a JSON API on the same routes. (`auto_controller.md › Auto API`)
- `mcp: :read_only` offers the model to an MCP client, such as Claude, at `/mcp`. Offer `:read_only` unless the person asks for a client that writes. Do not write an MCP server, a tool endpoint or an OAuth server of your own. (`auto_controller.md › Auto MCP`)

## When an action must do more than save a record, write a regular controller with the auto views

Write a Rails controller only when an action does more than create, update or destroy one record, such as calling a model method that also sends an email. Include `AutoController::AutoViewable` and declare `has_auto_views`, so its pages are the auto views. (`auto_controller.md › Making a Regular Controller Auto Viewable`)

```ruby
# Good
class ApprovalsController < ApplicationController
  include AutoController::AutoViewable, FusionPolicy::Authorizable

  has_auto_views model: Approval, only: [ :index ], sidebar: { icon: "check-badge", group: "Billing" }
end
```

## A controller of your own applies the policy itself

Include `FusionPolicy::Authorizable`. Load lists with `authorized_scope` and check a record with `authorize!`. In development and test, an action that renders without either raises `FusionPolicy::MissingAuthorization`. Elsewhere in your code, load records with `Model.for_user(user)`, never `Model.all`. (`users_and_access_control.md › Enforcing a Policy in a Controller`)

```ruby
# Good
def index
  @posts = authorized_scope(Post.all)
end

# BAD, DO NOT DO THIS
def index
  @posts = Post.all
end
```


# Auto controllers: Rails rules

## Every action is one of the seven; a new verb is a new resource

A controller has only `index`, `show`, `new`, `create`, `edit`, `update` and `destroy`. An action that is not one of them, such as closing a card, is a resource of its own: `resource :closure` with `create` and `destroy`. Never add a custom action or a `member` route. ([Rails Guides: Routing, "Resource Routing: the Rails Default"](https://guides.rubyonrails.org/routing.html#resource-routing-the-rails-default), ["Singular Resources"](https://guides.rubyonrails.org/routing.html#singular-resources); [Fizzy's routes](https://github.com/basecamp/fizzy/blob/main/config/routes.rb))

```ruby
# Good
resources :cards do
  resource :closure, only: %i[ create destroy ]
end

# BAD, DO NOT DO THIS
resources :cards do
  post :close, on: :member
end
```

## Nest a resource one level, under the record it belongs to

Nest a child's routes under its parent, and no deeper. ([Rails Guides: Routing, "Nested Resources"](https://guides.rubyonrails.org/routing.html#nested-resources))

```ruby
# Good
resources :invoices do
  resources :line_items
end

# BAD, DO NOT DO THIS
resources :clients do
  resources :invoices do
    resources :line_items
  end
end
```

## In a controller of your own, permit parameters with `params.expect`

In a controller you write yourself, read a form's parameters with `params.expect`. ([Rails Guides: Action Controller Overview, "expect"](https://guides.rubyonrails.org/action_controller_overview.html#expect))

```ruby
# Good
params.expect(approval: [ :note ])

# BAD, DO NOT DO THIS
params.require(:approval).permit(:note)
```
