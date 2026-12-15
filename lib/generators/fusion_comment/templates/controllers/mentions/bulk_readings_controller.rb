class Mentions::BulkReadingsController < ApplicationController
  def create
    Current.user.read_all_mentions!

    redirect_back_or_to root_path
  end
end
