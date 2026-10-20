---
paths: test/**
---

# Testing: Fusion rules

## One integration test per workflow, over HTTP

Write an integration test for each workflow, that walks it as a user does: open the page, see what is offered, do it, see where it lands. For most workflows write nothing else. (`testing.md › Test End-to-End Workflows`, `› Prioritize Integration Tests`)

## A system test only for what HTTP cannot reach

Write a system test only for JavaScript, Action Cable and Turbo Streams at work in the page. A workflow of pages, forms and redirects is an integration test, however many steps it has. System tests run on Playwright. (`testing.md › Use System Tests for Complex Interactions`)

## Assert with the Fusion test helpers

Use `sign_in_as`, `assert_response_success`, `assert_table_row`, `assert_submit_button`, `assert_form_field` and the rest, which read the page as the workflow does. Do not assert on CSS classes or markup when a helper says it. (`testing.md › Fusion Test Helpers`)

```ruby
# Good
sign_in_as :jack
get invoice_path(invoice)
assert_response_success with_title: "INV-1042"
assert_submit_button "Issue", to: invoice_issuances_path(invoice)

# BAD, DO NOT DO THIS
assert_select "h1.font-bold.text-2xl", "INV-1042"
assert_select "form[action='#{invoice_issuances_path(invoice)}'] button.btn-primary"
```

## Test a policy by asking the record, and check `visible_to` both ways

Assert the predicate, such as `approvable_by?(user)`. For `visible_to`, also run `assert_policy_consistent`, so the scope the index uses and the predicate a page uses agree. (`testing.md › Testing Policies`)

```ruby
# Good
assert invoices(:acme_september).approvable_by?(users(:priya))
assert_policy_consistent Invoice, :visible_to, users: User.all, records: Invoice.all
```

## Record a call to a language model with VCR, never mock it

Wrap a test that calls a provider in `VCR.use_cassette`. It records once with a real key and replays after that. Keys are kept out of cassettes for you. (`testing.md › Record HTTP Interactions with VCR`, `› Keep Secrets Out of Cassettes`)


# Testing: Rails rules

## Minitest with fixtures

Write tests with Minitest, which Rails ships, and set up data with fixtures in `test/fixtures/`. Do not add RSpec or FactoryBot. ([Rails Guides: Testing Rails Applications](https://guides.rubyonrails.org/testing.html), ["Fixtures"](https://guides.rubyonrails.org/testing.html#fixtures))

```ruby
# Good
test "an issued invoice cannot be edited" do
  assert_not invoices(:acme_september).editable_by?(users(:jack))
end

# BAD, DO NOT DO THIS
it "cannot be edited" do
  invoice = create(:invoice, :issued)
end
```
