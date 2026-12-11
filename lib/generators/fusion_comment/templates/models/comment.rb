class Comment < ApplicationRecord
  include Mentions

  # What the editor sends: HTML that opens with a tag.
  HTML = /\A\s*<[a-z][a-z0-9-]*[\s>\/]/i

  # A comment outlives its author: deleting a user leaves their comments without one.
  belongs_to :user, optional: true
  belongs_to :commentable, polymorphic: true

  has_rich_text :body

  validates :body, presence: true
  validate :files_within_size_limit

  before_validation :assign_user, on: :create
  # Search and the change log read columns, and the body is in Action Text's table.
  before_save { self.plain_text_body = body.to_plain_text }

  # Anyone who can see a record reads its comments and adds one. Only the author
  # edits a comment; the author or an admin deletes it.
  policy do
    owned_through :comments
    visible_to :anyone
    creatable_by :anyone
    editable_by :owner
    destroyable_by :owner, :admin
  end

  # A comment is written, edited and deleted on the page of the record it is on,
  # whose Comments tab the views below are built for. The comment's own pages list
  # and show: a form here would have no conversation to land in.
  has_auto_controller scope: -> { Current.user }, only: %i[ index show ], sidebar: false, searchable: true

  # Uncomment and edit once the parent models exist, e.g.:
  # has_nested_auto_controllers for_parents: [ Organization, Person ],
  #   permit: [ :body ]

  # An agent or an API client writes Markdown, which is stored as the HTML it makes.
  def body=(content)
    content = ApplicationController.helpers.markdown_to_html(content) if content.is_a?(String) && !content.match?(HTML)
    body.body = content
  end

  def edited?
    updated_at - created_at > 1.second
  end

  def files
    body.body&.attachables&.grep(ActiveStorage::Blob) || []
  end

  private

  def assign_user
    self.user = Current.user unless user.present?
  end

  def files_within_size_limit
    limit = Rails.configuration.fusion_comment.max_attachment_size
    return if files.all? { |file| file.byte_size <= limit }

    errors.add :body, "has a file larger than #{ActiveSupport::NumberHelper.number_to_human_size(limit)}"
  end
end
