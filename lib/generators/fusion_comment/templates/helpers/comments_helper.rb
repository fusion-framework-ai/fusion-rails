module CommentsHelper
  # The page of the record a comment is on, open at its Comments tab. Through the
  # record's auto controller, which may have a name or a namespace the model does not.
  def commented_record_url(comment)
    record = comment.commentable
    controller = AutoController.controller_for_model(record.class) || AutoController.controller_for_model(record.class.base_class)
    options = { tab: :comments, anchor: dom_id(comment), only_path: false }

    controller ? url_for(controller: "/#{controller.controller_path}", action: :show, id: record, **options) : polymorphic_url(record, options)
  end
end
