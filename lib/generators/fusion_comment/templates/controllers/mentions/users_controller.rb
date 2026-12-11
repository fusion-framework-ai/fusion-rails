# The users the editor offers when someone types @ in a comment on a record.
class Mentions::UsersController < ApplicationController
  OFFERED = 10
  # A user is checked against the record's policy one at a time, so only this many
  # name matches are read.
  CANDIDATES = 50

  def index
    record = GlobalID::Locator.locate_signed(params[:on], for: "mentions")
    raise ActiveRecord::RecordNotFound unless record && AutoController::Authorizable.viewable?(record)

    candidates = AutoController.search_in_scope(User, User.active.order(:first_name, :last_name), params[:filter])
    @users = candidates.limit(CANDIDATES).lazy.select { |user| Comment.mentionable_on?(record, user) }.first(OFFERED)

    render layout: false
  end
end
