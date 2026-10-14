class Comment < ApplicationRecord
  belongs_to :user
  belongs_to :commentable, polymorphic: true

  before_validation :assign_user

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
