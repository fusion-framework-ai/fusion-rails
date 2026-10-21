class Comment < ApplicationRecord
  # A comment outlives its author: deleting a user leaves their comments without one.
  belongs_to :user, optional: true
  belongs_to :commentable, polymorphic: true

  validates :body, presence: true

  before_validation :assign_user, on: :create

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

  def edited?
    updated_at - created_at > 1.second
  end

  private

  def assign_user
    self.user = Current.user unless user.present?
  end
end
