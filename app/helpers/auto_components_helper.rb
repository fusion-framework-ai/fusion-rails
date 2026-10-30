module AutoComponentsHelper
  # Pixel/rem sizes applied inline so icons render correctly regardless of whether
  # the host's Tailwind build compiled the equivalent w-N/h-N utility classes.
  ICON_SIZES = { xs: "0.875rem", sm: "1rem", md: "1.25rem", lg: "1.75rem" }.freeze

  # A daisyUI button. Renders a link (url:), a form button (method:, e.g. :delete),
  # or a plain <button> (default). `icon` names a partial in auto/icons.
  def button(label = nil, url: nil, method: nil, variant: nil, size: :md, icon: nil, type: nil, **opts, &block)
    render "auto/components/button",
      label: label, url: url, method: method, variant: variant, size: size,
      icon: icon, type: type, opts: opts, body: (capture(&block) if block)
  end

  # A daisyUI badge. `color` maps to a daisyUI color modifier (info, success, …).
  def badge(text, color: :neutral, size: :sm)
    render "auto/components/badge", text: text, color: color, size: size
  end

  # A daisyUI card. Optional clickable url (whole-card link) and image.
  def card(title: nil, url: nil, image: nil, &block)
    render "auto/components/card", title: title, url: url, image: image, body: (capture(&block) if block)
  end

  # A titled .panel section. The block is the section body (callers own the grid).
  def section(title = nil, &block)
    render "auto/components/section", title: title, body: (capture(&block) if block)
  end

  # A daisyUI alert. `type` => info/success/warning/error. `icon` names an auto/icons partial.
  # Named alert_box to avoid colliding with Rails' flash `alert` helper (a 0-arg
  # helper_method added by add_flash_types).
  def alert_box(message = nil, type: :info, icon: nil, **opts, &block)
    render "auto/components/alert",
      message: message, type: type, icon: icon, opts: opts, body: (capture(&block) if block)
  end

  # A labelled daisyUI fieldset. The block is the input(s); `for` is the id of the
  # input the label names.
  def field(label:, for: nil, &block)
    render "auto/components/field",
      label: label, input_id: binding.local_variable_get(:for), body: (capture(&block) if block)
  end

  def breadcrumbs(crumbs)
    render "auto/components/breadcrumbs", crumbs: crumbs
  end

  # Named pagination_nav to avoid colliding with AutoController's `pagination`
  # accessor (a 0-arg helper_method exposing the @pagination data).
  def pagination_nav(pagination)
    render "auto/components/pagination", pagination: pagination
  end

  def tab_button(label:, badge: nil)
    render "auto/components/tab_button", label: label, badge: badge
  end

  def sidebar_item(label:, url:, icon: nil, active: false)
    render "auto/components/sidebar_item", label: label, url: url, icon_name: icon, active: active
  end

  # A Heroicon, sized by token (xs/sm/md/lg) and styled by variant (:outline/:solid).
  # Sized inline (see ICON_SIZES) so it doesn't depend on the host compiling Tailwind
  # size utilities.
  def icon(name, size: :md, variant: :outline)
    dim = ICON_SIZES.fetch(size, ICON_SIZES[:md])
    heroicon(name, variant: variant, css_class: "shrink-0", style: "width: #{dim}; height: #{dim}")
  end

  # A daisyUI table shell (card + zebra table). The block is the <tbody> rows.
  def table(columns:, &block)
    render "auto/components/table", columns: columns, body: (capture(&block) if block)
  end

  # Design-system documentation block: a live preview (the block), the source
  # snippet, and a one-line list of options. Used only by the design system page.
  def component_example(code, options: nil, &block)
    render "auto/components/example", preview: capture(&block), code: code, options: options
  end
end
