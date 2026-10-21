require "test_helper"

class Fusion::Agent::ToolTest < ActiveSupport::TestCase
  class GetWeatherForecast < Fusion::Agent::Tool
    description "Get the current weather in a given location"
    parameter :location, desc: "The location name, e.g. San Francisco, CA"
    def execute(location:) = { location: location }
  end

  setup { @engager = users(:craig) }

  test "exposes the injected engager" do
    assert_equal @engager, GetWeatherForecast.new(@engager).engager
  end

  test "a tool built without an engager fails clearly when one is needed" do
    error = assert_raises(ArgumentError) { GetWeatherForecast.new.engager }
    assert_match "no engager", error.message
  end

  test "description and params build a JSON schema" do
    assert_equal "Get the current weather in a given location", GetWeatherForecast.description

    schema = GetWeatherForecast.new(@engager).parameters_schema
    assert_equal "object", schema["type"]
    assert schema["properties"].key?("location")
    assert_includes schema["required"], "location"
  end
end
