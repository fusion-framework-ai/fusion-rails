---
paths: app/views/**, app/helpers/**, app/assets/**
---

# Views: Fusion rules

## Change the least you can: a partial before a page

The auto views are partials. Replace one partial, with a file of the same name in the model's folder, such as `app/views/invoices/_system_info.html.erb`. Replace a whole page only when no partial will do. (`auto_controller.md › Extending the Auto Views`, `› Replacing a Partial`, `› Replacing a Page`)

```erb
<%# Good: app/views/invoices/_system_info.html.erb %>
<p class="text-sm text-base-content/60">Created <%= time_ago_in_words(resource.created_at) %> ago.</p>
```

## Use the partials that already have names

- The rows of an index: a partial named after the model, such as `app/views/products/_product.html.erb`. (`auto_controller.md › Replacing the Rows of the Index`)
- A model's tab on its parent's page: `_tab.html.erb` in the model's folder, with the parent as `parent`. (`auto_controller.md › Replacing a Tab`)
- Buttons before Edit and Delete: `_additional_action_buttons.html.erb`, with the record as `resource`. (`auto_controller.md › Adding Buttons to the Show Page`)

## Build from the Auto View Components

Build a view, or a partial you replace, from the helpers the auto views use: `button`, `badge`, `card`, `section`, `field`, `table`, `alert_box`, `breadcrumbs`, `pagination_nav`, `tab_button`, `icon` and `sidebar_item`. They take their colors from the theme, so the page matches every other. Never write the markup of a button, badge or card by hand, or an `<svg>` for an icon. (`auto_controller.md › Auto View Components`)

```erb
<%# Good %>
<%= button "Issue", url: invoice_issuances_path(resource), method: :post, variant: :primary, size: :sm %>
<%= badge "Requires approval", color: :warning %>

<%# BAD, DO NOT DO THIS %>
<button class="btn btn-primary btn-sm">Issue</button>
<span class="badge bg-yellow-200">Requires approval</span>
```

## Colors come from the theme

Change a color in the theme's variables in `app/assets/tailwind/themes.css`, and use daisyUI's color names (`primary`, `base-content`, `error` and so on) in classes. Never write a fixed color such as `bg-blue-200` or a hex value in a view: it breaks the dark theme. (`new_app.md › Styling the Application`)

## The layout, navbar, sidebar and logo are the application's files

Change them in `app/views/layouts/auto.html.erb`, `_navbar.html.erb`, `_sidebar.html.erb` and `app/views/shared/_logo.html.erb`. After changing the logo, run `bin/rails fusion_logo:rasterize` so emails show it. (`auto_controller.md › Changing the Layout, the Navbar, the Sidebar and the Logo`, `new_app.md › Styling the Application`)


## Show a time ago with `relative_time`

`relative_time(invoice.issued_at)` shows "3 hours ago", with the date and time on hover. Use it rather than `time_ago_in_words` or a JavaScript element. (`auto_controller.md › Auto View Components`)


## Render markdown with `markdown_to_html`, never `raw`

When a text is markdown, such as an agent's reply, render it with `markdown_to_html`. It removes raw HTML and keeps only safe links, so never pass the text to `raw`, `html_safe` or `simple_format`. (`auto_controller.md › Auto View Components`)

```erb
<%# Good %>
<div class="prose"><%= markdown_to_html(invoice.summary) %></div>

<%# BAD, DO NOT DO THIS %>
<div class="prose"><%= raw invoice.summary %></div>
```

# Views: Rails rules

## Build interaction with Hotwire, not a JavaScript framework

Use Turbo Drive, Frames and Streams to update the page from the server, and a small Stimulus controller for behavior Turbo cannot give. Do not add React, Vue or another front-end framework, or a JSON endpoint only for the page's own JavaScript. ([hotwired.dev](https://hotwired.dev/); [Rails Guides: Working with JavaScript in Rails, "Turbo"](https://guides.rubyonrails.org/working_with_javascript_in_rails.html#turbo))

```erb
<%# Good: the list updates when a comment is created %>
<%= turbo_stream.append dom_id(@invoice, :comments), partial: "comments/comment", locals: { comment: @comment } %>
```

## Logic belongs in a model or a helper, not in a view

A view renders. A calculation or a decision is a model method; formatting is a helper. ([Rails Guides: Action View Overview](https://guides.rubyonrails.org/action_view_overview.html))

```erb
<%# Good %>
<%= invoice.price_after_tax %>

<%# BAD, DO NOT DO THIS %>
<%= invoice.line_items.sum { |item| item.price_amount * (1 + item.tax_rate) } %>
```

## Build HTML with tag helpers, and never mark text safe that you did not write

Build markup with `tag` and `content_tag`, which escape what they are given. Call `html_safe` only on a string you wrote yourself. ([Rails API: ActionView::Helpers::TagHelper](https://api.rubyonrails.org/classes/ActionView/Helpers/TagHelper.html); [Rails API: ActiveSupport::SafeBuffer](https://api.rubyonrails.org/classes/ActiveSupport/SafeBuffer.html))

```ruby
# Good
tag.span(client.name, class: "font-medium")

# BAD, DO NOT DO THIS
"<span class=\"font-medium\">#{client.name}</span>".html_safe
```
