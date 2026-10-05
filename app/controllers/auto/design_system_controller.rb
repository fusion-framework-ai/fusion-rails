module Auto
  # A development-only style guide showcasing the fusion-auto-controller
  # component library across the available daisyUI themes. The route is only
  # registered when Rails.env.development? (see AutoController.draw_routes), and
  # the application's own sign-in guards it; there is no record to ask a policy
  # about, so it asks none.
  class DesignSystemController < ApplicationController
    layout -> { request.headers["Turbo-Frame"].present? ? false : "auto" }

    def index
    end
  end
end
