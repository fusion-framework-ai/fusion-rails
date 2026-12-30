# frozen_string_literal: true

namespace :fusion_mcp do
  desc "Install fusion-mcp: the tables an MCP client's OAuth sign-in is kept in, and the routes"
  task install: :environment do
    Rails::Command.invoke :generate, [ "fusion_mcp:install" ]
  end
end
