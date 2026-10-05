# frozen_string_literal: true

module FusionRails
  module Testing
    module PageAssertions
      # A successful response headed by the title, and optionally carrying a link. An
      # index heads itself with the title and a count badge, so a title given as a
      # string matches with or without the count after it.
      def assert_response_success(with_title:, and_link: nil, to: nil)
        assert_response :success
        title = with_title.is_a?(String) ? /\A\s*#{Regexp.escape(with_title)}(\s+[\d,]+)?\s*\z/ : with_title
        assert_select "h1", text: title
        assert_link and_link, to: to if and_link
      end

      # The tab button on a record's page, labelled and badged with how many it holds.
      def assert_child_tab(label, count:)
        assert_select "[role=tab]", text: /\A\s*#{Regexp.escape(label)}\s+#{count}\s*\z/, count: 1
      end

      # A row of the auto table whose first cell reads the text, and whose other cells read these.
      def assert_table_row(text, with: [])
        assert_select "table tbody th", text: text do |first_cells|
          row = first_cells.first.parent
          with.each { assert_select row, "td", text: it.to_s }
        end
      end

      def assert_no_table_row(text)
        assert_select "table tbody th", text: text, count: 0
      end
    end
  end
end

ActiveSupport.on_load(:action_dispatch_integration_test) do
  include FusionRails::Testing::PageAssertions
end
