# The smallest host that exercises the gem's railtie for real: autoload paths, the
# appended view path, the helpers, and AutoController.draw_routes. A hand copy of
# what fusion new and the generators leave behind, kept to what the request suite
# reads; the generator test checks the three patched files byte for byte.
require "bundler/setup"
require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
# The railtie sets config.importmap.paths and config.assets.paths at boot, and
# Bundler.require loads the gem, not the gems it depends on.
require "importmap-rails"
require "propshaft"
require "jbuilder"
require "turbo-rails"
Bundler.require(*Rails.groups)

module Dummy
  class Application < Rails::Application
    config.load_defaults 8.1
    config.root = File.expand_path("..", __dir__)
    config.eager_load = false
    config.logger = ActiveSupport::Logger.new(IO::NULL)
    config.secret_key_base = "dummy"
    config.active_support.deprecation = :stderr
    config.active_record.maintain_test_schema = false
    # As an app's test environment has them: 404 and 422 arrive as responses, and
    # forgery protection is off except where a test switches it on.
    config.action_dispatch.show_exceptions = :rescuable
    config.action_controller.allow_forgery_protection = false
    config.action_controller.default_url_options = { host: "www.example.com" }
    # As development has it, so that a request the application sends itself must carry its host.
    config.hosts << "www.example.com"
    # The default file store is resolved before config.root is set, so it would
    # land in whatever directory rake runs from.
    config.cache_store = :null_store
  end
end
