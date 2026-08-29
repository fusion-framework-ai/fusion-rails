# frozen_string_literal: true

module FusionRails
  module Testing
    module LinkAssertions
      def assert_link(text, to:)
        assert_select "a[href$=?]", URI(to).path, text: text
      end

      def assert_sidebar_link(text, to:)
        assert_select "#default-sidebar a[href$=?]", URI(to).path, text: text
      end

      def assert_no_link(text = nil, to:)
        assert_select "a[href$=?]", URI(to).path, { text: text, count: 0 }.compact
      end
    end
  end
end

ActiveSupport.on_load(:action_dispatch_integration_test) do
  include FusionRails::Testing::LinkAssertions
end
