---
paths: app/mailers/**, app/models/outbound_email.rb
---

# Mail

## Every sent email is already kept

Each email the application sends is kept as an `OutboundEmail`, shown on the Outbound emails pages. Do not add a table or a log of sent email. Read one with `OutboundEmail`, such as `OutboundEmail.order(:sent_at).last`. (`action_mailer_extensions.md › Tracking Sent Email`)
