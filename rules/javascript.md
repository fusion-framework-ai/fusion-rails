---
paths: app/javascript/**, config/importmap.rb, app/views/**
---

# JavaScript: Fusion rules

## Use the controllers Fusion ships before writing one

Fusion comes with `tabs`, `clipboard`, `row-link` and `fit-text` for your own views, and `theme` for a theme picker. Wire one of them in the markup before writing a controller that does the same. (`auto_controller.md › Stimulus Controllers`, `new_app.md › Styling the Application`)

```erb
<%# Good %>
<tr data-controller="row-link" data-row-link-url-value="<%= invoice_path(invoice) %>" data-action="click->row-link#visit">

<%# BAD, DO NOT DO THIS %>
<tr onclick="window.location = '<%= invoice_path(invoice) %>'">
```

## Keep the layout's controllers wired

The layout files use `sidebar` and `navbar-search` on a small screen. When you change `auto.html.erb`, `_navbar.html.erb` or `_sidebar.html.erb`, keep their `data-` attributes. (`auto_controller.md › Changing the Layout, the Navbar, the Sidebar and the Logo`)

## Keep the import map; to bundle, run `fusion_esbuild:install`

Fusion recommends the import map, for ease of development and deployment, and its controllers reach the page through it. To bundle with esbuild instead, run `bin/rails fusion_esbuild:install`. Never switch by hand, or Fusion's controllers stop working. (`new_app.md › Using a Bundler`)


# JavaScript: Rails rules

## A controller does one job, named for it, and any markup can reuse it

Name the controller for what it does, such as `clipboard`, not for the page that first needs it. It then works anywhere the markup asks for it. ([Stimulus Handbook: "Stimulus Controllers are Reusable"](https://stimulus.hotwired.dev/handbook/building-something-real#stimulus-controllers-are-reusable))

## Connect events in the markup, with `data-action`

Declare each event a controller handles in `data-action`, custom events included. For an event on the window or the document, add `@window` or `@document` to the event name. Never call `addEventListener` in `connect()`. ([Stimulus Reference: Actions, "Global Events"](https://stimulus.hotwired.dev/reference/actions#global-events))

```html
<!-- Good -->
<div data-controller="sidebar" data-action="click@window->sidebar#close">
```

```js
// BAD, DO NOT DO THIS
connect() { document.addEventListener("click", this.close) }
```

## Find elements with targets

Name the elements a controller works on as targets, and read them as `this.panelTarget`. Never search for them with `querySelector`. ([Stimulus Reference: Targets](https://stimulus.hotwired.dev/reference/targets))

## Pass data from the server as values

Give a controller its data as values, such as `data-row-link-url-value`, read as `this.urlValue`. Never read a global variable or parse the page for it. ([Stimulus Reference: Values](https://stimulus.hotwired.dev/reference/values))

## Add a package with `bin/importmap pin`

`bin/importmap pin` downloads the package to `vendor/javascript` and pins it in `config/importmap.rb`. Never copy a file into `vendor/javascript` by hand. ([importmap-rails: "Using npm packages via JavaScript CDNs"](https://github.com/rails/importmap-rails#using-npm-packages-via-javascript-cdns))
