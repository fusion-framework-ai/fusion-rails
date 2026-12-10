# fusion-agent Changelog

## Unreleased

* First public release.
* `uses_auto_tools` grants several engager-provided tools in one line: `uses_auto_tools :find_invoices, :show_invoice, :new_invoice`. A method exposed as a tool is still declared on its own with `uses_auto_tool`, since it needs a description.
* Agent tools return each record with a `reference`: the text that names the record in a message, such as its mention token. `SessionAgent`'s prompt tells it to copy the reference rather than build the token itself.
* `BackgroundResearchAgent` is given today's date, and asked to keep its briefing to 200 words.
* `bin/rails generate fusion_agent:session_chat` puts the session chat's declarations in a concern, `User::AgentAssisted`. It adds the concern to `User`'s include line.
* `provides_agent_tool_crud_access_to` finds each model as `has_many` would on the engager. `class_name:` grants a model the name doesn't find.
* A conversation takes its corners from the theme, where each part had a fixed `rounded-2xl` that no theme could change. The reply form and the user's messages follow `--radius-field`, as a textarea and daisyUI's chat bubble do, and a proposed change and a failed turn follow `--radius-box`, as a card and an alert do. The session chat's buttons follow `--radius-field`, as every button does. A theme that sets `--radius-field` and `--radius-box` to `0rem`, such as `terminal`, now squares them, as it squares fusion-rails' components. In fusion-rails' `light` and `dark` themes, which set `--radius-field` to `1rem`, the reply form, the messages and the buttons look as they did, and a proposed change and a failed turn have the `0.375rem` corners of `--radius-box`.
* fusion-agent needs ruby_llm 2.2. Replying to an agent saves the person's words without building RubyLLM's chat, as it did on 2.1. Since 2.2, RubyLLM's `add_message` builds the chat, so a reply needed the provider's key, and loaded the conversation and its attachments in the request, for the job to load again. A turn that can't reach the provider is recorded as `RubyLLM::ConnectionError`, which 2.2 wraps around Faraday's error.
* A proposed form taller than the conversation scrolls in at most 70% of its height. It took its full height, which left the conversation no room and pushed the reply form off the page.
* `new_` and `edit_` tools fill the fields of one child record that a form writes through `accepts_nested_attributes_for`, when the auto controller's `permit:` names them, such as `billing_contact_attributes: [ :name, :email_address ]`. The agent could not fill them, so it never asked for them, and the user met them as errors on saving. `edit_` fills them only for a child declared `update_only: true`. A list of children is still left to the user.

### Upgrading

* If the application's `db/schema.rb` has no `ruby_llm_queued_messages` table, its RubyLLM tables are 2.1's. Run `bin/rails generate ruby_llm:upgrade chat:Fusion::Agent::Engagement message:Fusion::Agent::Message`, then `bin/rails db:migrate`. In an application with fusion-agent installed, the generator writes only the migration.
* If the application has `app/agents/session_agent.rb`, its prompt still tells the agent to build mention tokens. In that file, replace the first paragraph of the `additionally` rules, and the string that `turn_based_guidance` returns, with the same parts of the gem's template, `lib/generators/fusion_agent/session_chat/templates/agents/session_agent.rb.tt`.
* Copy the gem's `lib/generators/fusion_agent/install/templates/fusion-agent.html` to `app/views/layouts/fusion-agent.safelist.html`, so Tailwind generates the corner classes the conversation now uses, and the height a proposed form is kept to.
* To let the theme round the session chat's buttons, delete `rounded-2xl` from each button's `class` in `app/views/conversations/_switcher.html.erb` and `app/views/conversations/index.html.erb`, as in their templates under `lib/generators/fusion_agent/session_chat/templates/views/conversations/`.
