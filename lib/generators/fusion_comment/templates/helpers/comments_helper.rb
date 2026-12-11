module CommentsHelper
  # The page of the record a comment is on, open at its Comments tab. Through the
  # record's auto controller, which may have a name or a namespace the model does not.
  def commented_record_url(comment)
    record = comment.commentable
    controller = AutoController.controller_for_model(record.class) || AutoController.controller_for_model(record.class.base_class)
    options = { tab: :comments, anchor: dom_id(comment), only_path: false }

    controller ? url_for(controller: "/#{controller.controller_path}", action: :show, id: record, **options) : polymorphic_url(record, options)
  end

  # The start of a comment as plain text, with each user it mentions picked out as
  # the comment itself shows them.
  def mention_excerpt(comment, length: 80)
    names = (comment.body.body&.attachables || []).grep(User).map { |user| "@#{user.name}" }

    highlight comment.plain_text_body.to_s.squish.truncate(length), names,
      highlighter: '<span class="font-semibold text-primary">\\1</span>'
  end

  # A record as the chip that opens its page, or as its name alone when it has no
  # page or the viewer may not open it: a chip that goes nowhere looks like a link.
  def record_chip_or_name(record, missing: "Deleted")
    return tag.span(missing, class: "font-semibold") unless record

    if AutoController.controller_for_model(record.class) && AutoController::Authorizable.viewable?(record, Current.user)
      mention_chip(record)
    else
      tag.span(breadcrumb_label(record), class: "font-semibold")
    end
  end
end
