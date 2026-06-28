module Auto
  class SearchController < ApplicationController
    skip_after_action :verify_fusion_authorization, raise: false
    
    layout -> { request.headers["Turbo-Frame"].present? ? false : "auto" }

    def index
      @query = params[:q].to_s
      @per_group = frame_request? ? 5 : 25
      @groups = Auto::Search.run(@query, per_group: @per_group)

      if frame_request?
        render partial: "auto/search/dropdown", locals: { groups: @groups, query: @query }
      end
    end

    private

    def frame_request?
      request.headers["Turbo-Frame"] == "fusion_global_search_results"
    end
  end
end
