# frozen_string_literal: true

module FusionRails
  module Testing
    module FormAssertions
      def assert_form_field(type:, with_name:)
        assert_select "input[type=?][name=?]", type.to_s, with_name, 1
      end

      def assert_no_form_field(with_name:)
        assert_select "[name=?]", with_name, count: 0
      end

      # The select named, offering exactly these options besides its prompt.
      def assert_select_field(name, with_options:)
        assert_select "select[name=?]", name, 1
        offered = css_select("select[name='#{name}'] option").reject { it["value"].blank? }.map(&:text)
        assert_equal with_options.sort, offered.sort
      end

      # A message in the errors alert above the form.
      def assert_form_error(text)
        assert_select "[role=alert].alert-error li", text: /#{Regexp.escape(text)}/
      end

      # The button inside the form whose action is the path.
      def assert_submit_button(text, to:)
        assert_select "form[action$=?] button", URI(to).path, text: text
      end

      def assert_no_submit_button(to:)
        assert_select "form[action$=?]", URI(to).path, count: 0
      end
    end
  end
end

ActiveSupport.on_load(:action_dispatch_integration_test) do
  include FusionRails::Testing::FormAssertions
end
