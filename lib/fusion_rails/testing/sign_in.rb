# frozen_string_literal: true

module FusionRails
  module Testing
    # sign_in_as :jack, as well as sign_in_as users(:jack). Rails' SessionTestHelper
    # takes the user; this resolves the fixture name first and hands on to it.
    # Prepended, so it runs first however the test helper orders its requires.
    module SignIn
      def sign_in_as(user, ...)
        user = users(user) if user.is_a?(Symbol)
        super
      end
    end
  end
end

ActiveSupport.on_load(:action_dispatch_integration_test) do
  prepend FusionRails::Testing::SignIn
end
