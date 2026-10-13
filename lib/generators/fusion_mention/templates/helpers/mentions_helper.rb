module MentionsHelper
  # Chat message content: markdown first, then mention tokens become record chips
  # and search links. Tokens are substituted after markdown_to_html because its
  # sanitize pass would strip the chips' classes; the tokens themselves ride through
  # markdown untouched, as plain text. visible_to: is explicit rather than ambient —
  # message partials also render in broadcasts, outside any request, where Current
  # is not set.
  def markdown_with_mentions(text, visible_to:)
    substitute_mentions(markdown_to_html(text), visible_to: visible_to)
  end

  # Token substitution alone, for HTML that isn't markdown — a proposal's
  # description, or any phrase a record token rides in. Text not marked safe is
  # escaped first, so only the chips and links this helper writes become markup.
  def substitute_mentions(html, visible_to:)
    html = ERB::Util.html_escape(html).to_str.gsub(Fusion::Mention::Token::RECORD) do
      token = Fusion::Mention::Token.new(type: $~[:type], id: $~[:id], label: $~[:label])
      record = token.resolve(visible_to: visible_to)
      record ? mention_chip(record) : token.label.to_s
    end
    html.gsub(Fusion::Mention::Token::SEARCH) do
      mention_search_link($~[:collection], CGI.unescapeHTML($~[:query])) || $~[:query]
    end.html_safe
  end

  private
    # One chip for every type, branched on capability, not class: a record with an
    # email address reads as a profile (avatar, email); everything else reads as a
    # standard card (its resource's sidebar icon, its type label in the show view's
    # title-label style). New granted resources arrive correctly dressed for free.
    def mention_chip(record)
      controller = AutoController.controller_for_model(record.class)
      url = url_for(controller: "/#{controller.controller_path}", action: :show, id: record)
      if record.respond_to?(:email_address) && record.email_address.present?
        render "mentions/chip", url: url, label: breadcrumb_label(record),
          visual: avatar_for(record, size: 32),
          sublabel: record.email_address,
          sublabel_class: "text-xs text-base-content/60"
      else
        render "mentions/chip", url: url, label: breadcrumb_label(record),
          visual: tag.span(icon(controller.sidebar_icon || "link", size: :sm),
            class: "w-8 h-8 rounded-full bg-base-content/10 shrink-0 inline-flex items-center justify-center"),
          sublabel: display_name_for(record.class),
          sublabel_class: "text-xs uppercase tracking-wide text-base-content/60"
      end
    end

    # The link out to the same search in the app — a plain link, not a chip: the
    # results themselves are the chips (the agent lays them out in a table).
    def mention_search_link(collection, query)
      searchable = AutoController.searchable_resources.find { |resource| resource[:name].to_s == collection }
      return unless searchable

      collection_name = display_name_for(searchable[:model]).pluralize
      link_to query.present? ? "#{collection_name} matching “#{query}”" : "All #{collection_name.downcase}",
        url_for(controller: "/#{searchable[:controller].controller_path}", action: :index, q: query.presence),
        data: { turbo_frame: "_top" }
    end
end
