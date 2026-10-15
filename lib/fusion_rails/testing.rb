# frozen_string_literal: true

# Assertions for the pages an auto-controller renders — its tables, its child tabs,
# its forms, its sidebar. They read the markup those views emit, so they belong
# beside the views rather than being copied into each app that renders them.
#
#   # test/test_helper.rb
#   require "fusion_rails/testing"
#
# Each file includes itself into integration tests as it loads, and every test case
# gets assert_policy_consistent.
require "fusion_policy/testing"
require "fusion_rails/testing/form_assertions"
require "fusion_rails/testing/link_assertions"
require "fusion_rails/testing/page_assertions"
require "fusion_rails/testing/sign_in"

ActiveSupport.on_load(:active_support_test_case) do
  include FusionPolicy::Testing
end
