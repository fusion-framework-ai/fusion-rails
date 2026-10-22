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

## Script the model's responses; record only to test the model's behavior

To test what the application does with an agent's turn, script the model's responses with `script_agent_responses`. Record a real exchange with VCR only when the test is about the model's own behavior, such as which tool it chooses for a prompt. Never stub RubyLLM, the library Fusion calls models through, or the provider's HTTP by hand. (`testing.md › Scripting the Model's Responses`, `› Record HTTP Interactions with VCR`)

```ruby
# Good
script_agent_responses(agent_tool_call(:find_invoices, query: "Acme Widgets"), agent_reply("Acme has INV-1041.")) do
  submit_agent_message "Which invoices has Acme Widgets been issued?"
end

# BAD, DO NOT DO THIS
RubyLLM::Chat.any_instance.stubs(:complete).returns(reply)
```


## Assert where a request redirects, and follow it when the workflow continues there

Assert where a request redirects with `assert_redirected_to`. When the workflow continues on that page, call `follow_redirect!` and assert what it shows. (`testing.md › Prioritize Integration Tests`)

## Test a refusal over HTTP

When a role may not do something, make the request as that role and assert `:forbidden`, and assert that the page offers no button for it. A nested controller whose `parent_scope:` excludes the parent answers 404, not 403. (`users_and_access_control.md › Custom Policy Permissions`, `auto_controller.md › Restricting a Nested Controller by Its Parent's State`)

```ruby
# Good
sign_in_as :jack
get invoice_path(invoice)
assert_no_submit_button to: invoice_approvals_path(invoice)
post invoice_approvals_path(invoice), params: { approval: { note: "Agreed." } }
assert_response :forbidden
```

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

## In a system test, wait with Capybara's matchers, never with `sleep`

Assert what the page shows with Capybara's matchers, which wait for it. Read the database only after the page shows the change. Never call `sleep`. ([Capybara: "Asynchronous JavaScript (Ajax and friends)"](https://github.com/teamcapybara/capybara#asynchronous-javascript-ajax-and-friends))

```ruby
# Good
click_on "Approve"
assert_text "Approved"
assert invoice.reload.approved?

# BAD, DO NOT DO THIS
click_on "Approve"
sleep 1
assert invoice.reload.approved?
```
