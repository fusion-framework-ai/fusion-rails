require "test_helper"

class Fusion::Mcp::ToolSetTest < ActiveSupport::TestCase
  test "two controllers that offer one tool name are refused, with both named" do
    one = Fusion::Mcp::ToolSet.tools.find { |tool| tool.name == "find_projects" }
    other = one.with(controller: LedgersController)

    error = assert_raises(ArgumentError) { Fusion::Mcp::ToolSet.new.send(:refuse_a_name_used_twice, [ one, other ]) }

    assert_equal "ProjectsController and LedgersController both offer the MCP tool find_projects. Give one of them controller_name:.", error.message
  end
end
