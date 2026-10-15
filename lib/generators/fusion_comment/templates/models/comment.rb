class Comment < ApplicationRecord
  # A comment outlives its author: deleting a user leaves their comments without one.
  belongs_to :user, optional: true
  belongs_to :commentable, polymorphic: true

  before_validation :assign_user, on: :create

  policy everything: :anyone

  has_auto_controller scope: -> { Current.user },
    after_save_redirect_to: :parent, sidebar: false, searchable: true

  # Uncomment and edit once the parent models exist, e.g.:
  # has_nested_auto_controllers for_parents: [ Organization, Person ],
  #   permit: [ :body ]

  private

  def assign_user
    self.user = Current.user unless user.present?
  end
end
