# A controller of the app's own with a form and no index (test/requests/html/auto_views_test.rb).
class QuickTagsController < ApplicationController
  include AutoController::AutoViewable

  has_auto_views model: Tag, name: "Quick tag", only: %i[ new create ], sidebar: false

  def new
    @tag = Tag.new
  end

  def create
    @tag = Tag.create!(params.expect(tag: [ :name ]))
    redirect_to recent_tag_path(@tag)
  end
end
