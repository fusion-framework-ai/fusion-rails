# Action Mailer Extensions

Fusion keeps a record of every email the application sends, so a question about an email is answered by looking at it.

--------------------------------------------------------------------------------

## Tracking Sent Email

Every email the application sends is kept as an `OutboundEmail`. Open Outbound emails in the sidebar to find one by its subject or its mailer:

![The Outbound emails index, reached from Outbound emails under Notifications in the sidebar: a search bar and a table with the recipient, the subject and the time each email was sent](../assets/images/action_mailer_index.png)

To read one in code:

```ruby
email = OutboundEmail.order(:sent_at).last
email.subject       # => "Invoice INV-1041"
email.to            # => ["accounts@acme.example"]
email.sent_to       # => "accounts@acme.example"
email.from          # => ["me@example.com"]
email.sent_by       # => "me@example.com"
email.mailer_class  # => "InvoiceMailer"
email.mailer_action # => "issued"
email.html_body     # => "<!DOCTYPE html>…"
email.text_body     # => "Invoice INV-1041 was issued on 2026-09-30.\n…"
```

Only an administrator can open these pages, because the generated `OutboundEmail` declares `policy visible_to: :admin`. [Change the policy](users_and_access_control.md#declaring-a-policy) to open them to others. The columns and the sidebar entry are set on the `has_auto_controller` line in `app/models/outbound_email.rb`, as for [any model](auto_controller.md#configuring-the-auto-views). To stop recording, take `EmailLogger` out of `config.action_mailer.observers` in `config/application.rb`.
