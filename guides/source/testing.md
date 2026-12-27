# Testing

A test in a Fusion application walks a workflow the way a user does: open the page, see what is offered, do it, and see where it lands. The test reads as the workflow, step by step, and runs over HTTP, without a browser.

--------------------------------------------------------------------------------

## Test End-to-End Workflows

Because Fusion generates the controllers and the views, you can work at a higher level: the goals of the application, its workflows, and the end-to-end interactions that carry them out. You did not write the controllers or the views, so you don't really need to test them. Test the workflows: what each user can do, what they see, and where each step takes them. A workflow exercises the behavior you care about: who can do what, and how. That behavior is the model's declarations, its policy and its validations, reached through the pages Fusion makes from them.

### Prioritize Integration Tests

An integration test is simple to write, fast and deterministic, and it reads as the steps of the workflow. Write one for each workflow, and for most workflows write nothing else.

Fusion adds assertions to integration tests that make them easier to write, clearer, and about the workflow rather than the markup: `assert_response_success`, `assert_submit_button`, `assert_table_row` and the rest, in [Fusion Test Helpers](#fusion-test-helpers). Name the file and the test for the workflow. Write a comment before each step saying what happens, and under it the request and what the page then shows:

```ruby
# test/integration/issue_an_invoice_test.rb
require "test_helper"

class IssueAnInvoiceTest < ActionDispatch::IntegrationTest
  test "issuing an invoice that requires approval" do
    # Given a newly created invoice
    sign_in_as :jack
    get client_path(clients(:acme))
    assert_response_success with_title: "Acme Widgets",
      and_link: "New invoice", to: new_client_invoice_path(clients(:acme))
    assert_difference "Invoice.count", 1 do
      post client_invoices_path(clients(:acme)), params: { invoice: { number: "INV-1042" } }
    end
    invoice = Invoice.find_by!(number: "INV-1042")
    assert_redirected_to client_invoice_path(clients(:acme), invoice)

    # It cannot be issued until it is approved
    follow_redirect!
    assert_response_success with_title: "INV-1042"
    assert_select ".badge", "Requires approval"
    assert_no_submit_button to: invoice_issuances_path(invoice)

    # When a manager approves the invoice
    sign_in_as :priya
    get invoice_path(invoice)
    assert_response_success with_title: "INV-1042",
      and_link: "New approval", to: new_invoice_approval_path(invoice)
    post invoice_approvals_path(invoice), params: { approval: { note: "Agreed with Acme on the 1st." } }
    assert_redirected_to invoice_path(invoice, params: { tab: "approvals" })

    # Then the invoice can be issued
    sign_in_as :jack
    get invoice_path(invoice)
    assert_submit_button "Issue", to: invoice_issuances_path(invoice)
    assert_difference "Issuance.count", 1 do
      post invoice_issuances_path(invoice)
    end
    assert_redirected_to invoice_path(invoice)

    # And it shows as issued today
    follow_redirect!
    assert_select ".badge", "Issued"
    assert_select "p", Date.current.strftime("%B %-d, %Y")
  end
end
```

### Use System Tests for Complex Interactions

Write a system test only for what HTTP cannot reach: JavaScript, Action Cable and Turbo Streams at work in the page. A workflow of pages, forms and redirects is not a system test, however many steps it has. Fusion uses Playwright rather than Selenium by default, so system tests are much faster, less brittle and less flaky.

The session chat is the case. Posting the question returns at once. A job writes the reply and pushes it into the open page over Action Cable. No request ever returns it, so only a browser sees it arrive:

```ruby
# test/system/finding_an_invoice_via_the_agent_test.rb
require_relative "application_system_test_case"

class FindingAnInvoiceViaTheAgentTest < ApplicationSystemTestCase
  test "finding an invoice via the agent" do
    script_agent_responses(
      agent_tool_call(:find_invoices, query: "Acme Widgets"),
      agent_reply("Acme Widgets has been issued INV-1041.")
    ) do
      sign_in_as :jack
      visit session_path

      submit_agent_message "Which invoices has Acme Widgets been issued?"
      assert_agent_response_contains "INV-1041"
    end
  end
end
```

The test scripts the model's responses, so it needs no provider key. [Scripting the Model's Responses](#scripting-the-models-responses) says how.

```bash
$ bin/rails test:system
$ VISIBLE=1 PLAYWRIGHT_SLOWMO=400 bin/rails test test/system/finding_an_invoice_via_the_agent_test.rb
```

To watch a test that fails, run it with `VISIBLE=1`, which shows the browser, and `PLAYWRIGHT_SLOWMO`, which waits that many milliseconds between steps. A failed step also leaves a picture in `tmp/screenshots/`. A Turbo Stream broadcast reaches the browser because `fusion new` set the test environment's Action Cable to the async adapter.

### Fusion Test Helpers

Every test has these, from `require "fusion_rails/testing"` and `require "fusion_agent/testing"` in `test/test_helper.rb`. An assertion reads the response of the last request. Give a text as `assert_select` takes it, a string to equal the element's text or a regular expression to match it. Give `to:` the whole path, or a URL; it must end the link's `href` or the form's `action`.

| Helper | What it does |
|---|---|
| `sign_in_as user` | Signs in as the user or the fixture name. In an integration test it writes the session cookie; in a system test it fills the sign-in form. |
| `submit_agent_message text` | Sends the message from the chat composer and returns when the agent has replied. |
| `assert_agent_response_contains text` | The text is in one of the agent's replies. |
| `script_agent_responses *responses { }` | Stands in for the model inside the block. Each response answers the next request to the model. See [Scripting the Model's Responses](#scripting-the-models-responses). |
| `agent_reply text` | A scripted response containing the text. |
| `agent_tool_call name, **arguments` | A scripted response asking to call one of the agent's tools. |
| `assert_policy_consistent Model, :visible_to, users:, records:` | The scope `Model.for_user(user)` and the predicate `visible_to?` agree for every user and record. Only `visible_to` has a scope, so any other verb raises `ArgumentError`. See [Testing Policies](#testing-policies). |
| `assert_response_success with_title:, and_link:, to:` | A successful response headed by the title; an index's heading matches on the title alone, without its count. With `and_link:` and `to:`, the page has that link. Each frame that loads after the page, such as a tab's rows, loads too. |
| `assert_table_row text, with:` | A row of the index whose first cell is the text, with the other cells in `with:`, in order. |
| `assert_no_table_row text` | No row whose first cell is the text. |
| `assert_child_tab label, count:` | A tab on a record's page, with the count of records in it that the signed-in user may see. |
| `assert_link text, to:` | A link to the path, anywhere on the page. |
| `assert_no_link text, to:` | No link to the path. |
| `assert_sidebar_link text, to:` | A link to the path in the sidebar. |
| `assert_form_field type:, with_name:` | An input of the form, by its `type` and its `name`, such as `invoice[number]`. |
| `assert_no_form_field with_name:` | No input with that name. |
| `assert_select_field name, with_options:` | A select offering exactly those options. |
| `assert_form_error text` | A message in the errors alert above the form. |
| `assert_submit_button text, to:` | The button of the form whose action is the path. |
| `assert_no_submit_button to:` | No form whose action is the path. |

The rows of a tab on a record's page load after the page, in a Turbo frame. `assert_response_success` requests each frame, and fails on one that does not load, naming it. To read the rows, request the nested index with the header `Turbo-Frame: auto-collection-<route key>`, such as `auto-collection-invoices`.

## Testing Policies

Ask the record: a policy gives it a predicate for each of its verbs, the verb with a question mark, for `visible_to`, `creatable_by`, `editable_by`, `destroyable_by` and any verb the model adds:

```ruby
# test/models/invoice_policy_test.rb
require "test_helper"

class InvoicePolicyTest < ActiveSupport::TestCase
  test "Priya approves an invoice and Jack does not" do
    assert invoices(:acme_september).approvable_by?(users(:priya))
    assert_not invoices(:acme_september).approvable_by?(users(:jack))
  end

  test "the scope and the predicate of visible_to agree" do
    assert_policy_consistent Invoice, :visible_to, users: User.all, records: Invoice.all
  end
end
```

Check `visible_to` with `assert_policy_consistent`, because that rule is used twice: as SQL by the scope `Invoice.for_user(user)`, which the index uses, and as Ruby by the predicate `invoice.visible_to?(user)`, which a page uses. A rule written as a block, or a [derived role](users_and_access_control.md#creating-derived-policy-roles), is written once each way, and the two can disagree. The assertion runs both for each user, and when they disagree it fails naming the user and the ids each one returned. Give it every record, since the scope reads the whole table, and users on both sides of the rule.

## Scripting the Model's Responses

To test what your application does with an agent's turn, script the model's responses with `script_agent_responses`. A turn may ask the model several times, for example once to call a tool and again to answer with the tool's result. Each scripted response answers the next request, in order. Everything else in the turn runs as in production: the job, the tools, the stored messages and the page updates. The test needs no provider key and no recording.

* `agent_reply(text)` is a response containing the text.
* `agent_tool_call(name, **arguments)` is a response asking to call one of the agent's tools. Fusion runs the tool and sends its result to the model, and the next scripted response answers that request.

Fusion also checks a conversation's first reply, by asking the model whether the reply answers the person. `script_agent_responses` answers that check with yes, so a script holds only the agent's responses.

In a conversation, a scripted reply reaches the page as a real one does: [word by word](../../fusion-agent/guides/agent.md#watching-a-reply-arrive), and then saved.

The test fails when the agent asks the model more times than the script has responses, or when a scripted response is never used. The failure message says how many times the agent asked the model.

Script the model by default. Record a real exchange with VCR only when the test is about the model's own behavior, such as which tool it chooses, or what it writes in reply to your prompt.

### Scripting a Dictation

To test a page where a person [dictates a reply](../../fusion-agent/guides/agent.md#dictating-a-reply), script the text with `script_dictation`. Whatever is dictated inside the block comes out as that text. The policy check and the reply form run as in production, and the test needs no provider key:

```ruby
script_dictation("Which invoices has Acme Widgets been issued?") do
  post fusion_agent_engagement_dictations_path(conversation), params: { audio: file_fixture_upload("question.wav", "audio/wav") }
end
assert_includes response.body, "Which invoices has Acme Widgets been issued?"
```

With a realtime model the browser opens a socket, so the test is a system test. Inside the block the socket is the test server's own, and it answers as the provider does: with the first half of the words once it hears the microphone, and with all of them when the person lets go.

```ruby
script_dictation("Which invoices has Acme Widgets been issued?") do
  visit session_path
  find_button("Dictate").hover
  page.driver.with_playwright_page { |browser_page| browser_page.mouse.down }
  assert_field "content", with: "Which invoices has"

  page.driver.with_playwright_page { |browser_page| browser_page.mouse.up }
  assert_field "content", with: "Which invoices has Acme Widgets been issued?"
end
```

The browser of that test needs a microphone it gives without asking. Start Chrome with `--use-fake-ui-for-media-stream` and `--use-fake-device-for-media-stream`.

The test fails when nothing is dictated inside the block.

## Record HTTP Interactions with VCR

VCR records a real HTTP exchange, such as a model's reply to your prompt, and replays it in later runs. A new application has VCR set up, from `fusion_system_tests/vcr` in `test/test_helper.rb`. Wrap a test that calls a language model provider in `VCR.use_cassette` and name the cassette, as the [system test](#use-system-tests-for-complex-interactions) does.

VCR records when the cassette file does not exist and replays it when it does. Run the test once with the provider's key set to record it. After that the test makes no request, and deleting the cassette records it again. [VCR's README](https://github.com/vcr/vcr) covers the rest.

```bash
$ ANTHROPIC_API_KEY=your-key bin/rails test test/system/finding_an_invoice_via_the_agent_test.rb
```

A conversation asks the provider to stream its reply, and a cassette holds the reply as it was sent. A cassette of a conversation recorded before fusion-agent streamed replies does not replay: delete it and record it again. A replayed reply reaches the page in one piece.

### Keep Secrets Out of Cassettes

A cassette is committed, so a key must not be written into it. `fusion_system_tests/vcr` replaces each provider's key with a placeholder wherever it appears, in `Authorization`, `X-Api-Key` or `X-Goog-Api-Key`:

```yaml
# test/vcr_cassettes/assistant/acme_invoices.yml
---
http_interactions:
- request:
    method: post
    uri: https://api.anthropic.com/v1/messages
    headers:
      X-Api-Key:
      - "<ANTHROPIC_API_KEY>"
```

To hide another secret, add a filter after that `require` in `test/test_helper.rb`:

```ruby
# test/test_helper.rb
require "fusion_system_tests/vcr"
VCR.configure do |config|
  config.filter_sensitive_data("<WEBHOOK_SECRET>") { ENV["WEBHOOK_SECRET"] }
end
```

WARNING: Read a new cassette before you commit it. A key in it is a key given away.
