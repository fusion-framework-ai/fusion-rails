class Mentions::ReadingsController < ApplicationController
  def create
    mention = Current.user.mentions.find(params[:mention_id])
    mention.read!

    redirect_to helpers.commented_record_url(mention.comment)
  end
end
