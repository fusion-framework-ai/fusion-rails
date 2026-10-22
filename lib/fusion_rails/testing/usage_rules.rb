# frozen_string_literal: true

module FusionRails
  module Testing
    # One test in every application's suite: the usage rules installed in .claude/
    # are the ones the bundled gems ship. A coding agent follows the installed copy,
    # and after `bundle update` that copy describes the version the app left behind.
    class UsageRulesTest < ActiveSupport::TestCase
      test "the installed usage rules match the bundled fusion gems" do
        stale = FusionSkills.out_of_date(Rails.root.to_s)

        assert_empty stale, <<~MESSAGE
          #{stale.size} installed #{stale.size == 1 ? 'file is' : 'files are'} behind the bundled fusion gems:
          #{stale.map { |path| "  #{path}" }.join("\n")}
          Run: bin/rails fusion:update
        MESSAGE
      end
    end
  end
end
