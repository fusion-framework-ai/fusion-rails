# frozen_string_literal: true

module FusionMcp
  # Wires the gem's app/ tree into the host, as FusionRails::Railtie does: a Railtie
  # and not an Engine, so Fusion::Mcp:: classes autoload in the host's own namespace.
  class Railtie < Rails::Railtie
    GEM_ROOT = File.expand_path("../..", __dir__)
    APP_PATH = File.join(GEM_ROOT, "app")

    initializer "fusion_mcp.autoload_paths", before: :set_autoload_paths do |app|
      app.config.autoload_paths << File.join(APP_PATH, "controllers") << File.join(APP_PATH, "controllers/concerns") << File.join(APP_PATH, "models")
    end

    # Appended, so an application's own file at the same path wins.
    initializer "fusion_mcp.view_paths" do
      ActiveSupport.on_load(:action_controller_base) do
        append_view_path File.join(APP_PATH, "views")
      end
    end

    # An auto controller answers a tool call as it answers the application's API. The
    # tools are read from the routes, so they are forgotten when the code reloads.
    config.to_prepare do
      AutoController.include Fusion::Mcp::ToolCallable
      Fusion::Mcp::ToolSet.reset
    end

    # The tools are read from the routes, so they are read again when the routes load.
    # Where the code is loaded whole, they are read at once: two controllers that offer
    # one tool name then stop the boot, and not a client's first request.
    config.after_routes_loaded do |app|
      Fusion::Mcp::ToolSet.reset
      Fusion::Mcp::ToolSet.tools if app.config.eager_load
    end

    # After the application's initializers, so nothing there leaves Doorkeeper with settings
    # weaker than these. Last here, because a railtie's initializers run in the order written.
    initializer "fusion_mcp.authorization_server", after: :load_config_initializers do
      FusionMcp::AuthorizationServer.configure
    end

    rake_tasks do
      load File.join(GEM_ROOT, "lib", "tasks", "fusion_mcp.rake")
    end
  end
end
