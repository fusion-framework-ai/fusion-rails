# Fusion Rails Guides

Rails comes batteries included, Fusion makes it nuclear. Model the business in rich models and Fusion writes the controllers, the views and the agent tools for you.

--------------------------------------------------------------------------------

## Fusion at a Glance

In Fusion the model is the main abstraction. Generally you don't need controllers or even views, especially when starting out. The model defines what it is, who can do what with it, through which controller actions, and what it exposes to agents. Fusion does the rest.

```ruby
# app/models/invoice.rb

# UUIDv7 ids and change tracking by default
class Invoice < ApplicationRecord
  # Statuses shown as filterable badges
  enum :status, { draft: "draft", approved: "approved", issued: "issued",
    remitted: "remitted", refunded: "refunded", canceled: "canceled" },
    default: :draft

  # Currency based money as a core type
  money :price_before_tax, :total_tax, :price_after_tax

  # Each capability in a concern of its own
  include ClientScoped, Numberable, Itemizable, Ledgerable
  include Approvable, Issuable, Remittable
  include Reissuable, Refundable, Cancelable
  include Commentable, Fusion::Agent::Engagable

  # Declarative policies clearly expressed in the model
  policy do
    visible_to :member
    creatable_by :member
    editable_by :member
    destroyable_by :admin

    # Define custom verbs in place that 'just work'
    approvable_by :admin
    issuable_by :member
    reissuable_by :member
    remittable_by :member
    refundable_by :admin
    cancelable_by :admin
  end

  # Have Fusion create controllers and views for us
  has_auto_controller key_attributes: [ :number, :status, :price_after_tax ],
    field_groups: {
      invoice: [ :number, :client_id, :status ],
      amounts: [ :price_before_tax, :total_tax, :price_after_tax ],
      dates: [ :issued_on, :due_on, :remitted_on, :refunded_on, :canceled_on ]
    },
    searchable: true, sidebar: { icon: "banknotes", group: "Billing" }

  # Multiple subordinate controllers are trivial:
  # /clients/:client_id/invoices, etc.
  # /projects/:project_id/invoices, etc.
  has_nested_auto_controllers for_parents: [ Client, Project ], permit: [ :number ]

  # Have Fusion create AI Agent tools for us
  provides_agent_tool_crud_access_to :invoices, :line_items, :approvals, :issuances,
    :reissuances, :cancellations, :refunds, :remittances
end
```
