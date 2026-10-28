require "dummy_helper"

# Two models that route under the same name would otherwise merge into one route,
# answered by whichever controller was declared last.
class RouteOwnerTest < ActiveSupport::TestCase
  setup { @routes = AutoController.root_routes.deep_dup }
  teardown { AutoController.root_routes = @routes }

  test "two models with the same route name are refused" do
    AutoController.register_root_route(name: :widgets, owner: "Widget")

    error = assert_raises(ArgumentError) { AutoController.register_root_route(name: :widgets, owner: "Order::Widget") }
    assert_equal "Widget and Order::Widget both route as widgets. Give one of them controller_name: or path:.", error.message
  end

  test "a route registered for a child to nest under takes its owner later" do
    AutoController.register_root_route(name: :widgets)
    AutoController.register_root_route(name: :widgets, owner: "Widget")

    assert_equal "Widget", AutoController.root_routes.find { it[:name] == :widgets }[:owner]
  end
end
