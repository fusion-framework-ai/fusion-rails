class AutoController
  # A nested resource is created under something, and the rule that governs creating
  # it is often that something's rather than its own: whether a user may close a
  # review is the review's `closable_by`, and the Closure the controller checks is
  # built with no review to ask.
  module ParentAuthorizable
    extend ActiveSupport::Concern

    included do
      before_action :authorize_from_parent_record
    end

    private

    def authorize_from_parent_record
      return unless parent_record

      result = FusionPolicy.check(Current.user, parent_record, authorized_by_parent)
      raise FusionPolicy::NotAuthorized, result unless result.authorized?
    end
  end
end
