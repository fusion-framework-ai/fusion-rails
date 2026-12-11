class Mentions::BulkReadingsController < ApplicationController
  def create
    Current.user.mentions.unread.update_all(read_at: Time.current)

    redirect_back_or_to root_path
  end
end
