# The generated application has no model of its own, so the harness adds this one:
# a record with a page and a Comments tab, for the system tests of comments.
class Invoice < ApplicationRecord
  include Commentable

  policy everything: :member
  has_auto_controller
end
