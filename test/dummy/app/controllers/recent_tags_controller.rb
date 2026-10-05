# A controller of the app's own with the auto views: the index is a query of its
# own, and the pages offer only the two actions it defines.
class RecentTagsController < ApplicationController
  include AutoController::AutoViewable

  has_auto_views model: Tag, name: "Recent tag", sidebar: { icon: "clock", group: "Recent" }

  def index
    @tags = Tag.where(created_at: 1.day.ago..).order(created_at: :desc)
  end

  def show
    @tag = Tag.find(params[:id])
  end
end
