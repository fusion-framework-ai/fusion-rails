---
paths: app/mailers/**, app/models/outbound_email.rb
---

# Mail: Fusion rules

## Every sent email is already kept

Each email the application sends is kept as an `OutboundEmail`, shown on the Outbound emails pages. Do not add a table or a log of sent email. Read one with `OutboundEmail`, such as `OutboundEmail.order(:sent_at).last`. (`action_mailer_extensions.md › Tracking Sent Email`)


# Mail: Rails rules

## Send mail from a job, after the commit

Deliver with `deliver_later`, and from an `after_commit` callback when a record change sends it, so an email never goes out for a change that rolled back. ([Rails Guides: Action Mailer Basics, "Call the Mailer"](https://guides.rubyonrails.org/action_mailer_basics.html#call-the-mailer); [Active Record Callbacks, "Transaction Callbacks"](https://guides.rubyonrails.org/active_record_callbacks.html#transaction-callbacks))

```ruby
# Good
after_create_commit { InvoiceMailer.with(invoice: self).issued.deliver_later }

# BAD, DO NOT DO THIS
after_create { InvoiceMailer.with(invoice: self).issued.deliver_now }
```
