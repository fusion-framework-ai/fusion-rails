module Auto
  # A development-only style guide showcasing the fusion-auto-controller
  # component library across the available daisyUI themes. The route is only
  # registered when Rails.env.development? (see AutoController.draw_routes).
  class DesignSystemController < ApplicationController
    layout -> { request.headers["Turbo-Frame"].present? ? false : "auto" }

    def index
      authorize!(Current.user)
    end
  end
end
