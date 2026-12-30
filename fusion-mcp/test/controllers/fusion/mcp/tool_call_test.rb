require "test_helper"

# A tool call is the application's own JSON request, sent through the router. Every
# tool is called here once, at the root and under a parent.
class Fusion::Mcp::ToolCallTest < ActionDispatch::IntegrationTest
  setup do
    @member = sign_up("ringo@example.com", role: :member)
    @token = access_token(@member, permission: :write)
    @organization = Organization.create!(name: "Apple Corps")
    @project = Project.create!(name: "Rooftop concert", organization: @organization)
  end

  test "each tool of a top-level controller runs the controller's own action" do
    found = call_tool("find_projects", query: "rooftop")
    assert_equal [ "Rooftop concert" ], found["records"].pluck("name")
    assert_nil found["next_page"]

    shown = call_tool("show_project", id: @project.id)
    assert_equal project_url(@project), shown["url"]
    assert_equal "Apple Corps", shown.dig("organization", "name")

    created = call_tool("create_project", name: "Let It Be", organization_id: @organization.id, budget: "USD 250")
    assert_not @tool_failed
    assert_equal "Let It Be", created["name"]
    assert_equal Money.new(250, "USD"), Project.find(created["id"]).budget

    changed = call_tool("update_project", id: @project.id, status: "closed")
    assert_equal "closed", changed["status"]
    assert_equal "Rooftop concert", @project.reload.name

    assert_equal({ "destroyed" => true }, call_tool("destroy_project", id: created["id"], token: access_token(sign_up("george@example.com", role: :admin), permission: :write)))
    assert_not Project.exists?(created["id"])
  end

  test "each tool of a nested controller takes its parent's id" do
    created = call_tool("create_project_task", project_id: @project.id, title: "Carry the amplifiers")
    assert_not @tool_failed
    assert_equal @project, Task.find(created["id"]).project

    other = Project.create!(name: "Abbey Road", organization: @organization)
    other.tasks.create!(title: "Cross the road")

    assert_equal [ "Carry the amplifiers" ], call_tool("find_project_tasks", project_id: @project.id)["records"].pluck("title")
    assert_equal "Carry the amplifiers", call_tool("show_project_task", project_id: @project.id, id: created["id"])["title"]
    assert call_tool("update_project_task", project_id: @project.id, id: created["id"], done: true)["done"]

    call_tool("show_project_task", project_id: other.id, id: created["id"])
    assert @tool_failed
  end

  test "a client the user signed in with OAuth runs the same tools" do
    https!
    oauth_token = issue_oauth_token(@member, scopes: "read write")

    assert_equal "Rooftop concert", call_tool("show_project", id: @project.id, token: oauth_token)["name"]
    assert_equal "Get Back", call_tool("create_project", name: "Get Back", organization_id: @organization.id, token: oauth_token)["name"]
    assert_not @tool_failed
  end

  private
    def issue_oauth_token(user, scopes:)
      application = Doorkeeper::Application.create!(name: "Claude", uid: "claude", redirect_uri: "https://claude.example/callback",
        scopes: "read write", confidential: false)
      Doorkeeper::AccessToken.create!(application: application, resource_owner_id: user.id, scopes: scopes,
        resource: "https://www.example.com/mcp", expires_in: 3600).plaintext_token
    end
end
