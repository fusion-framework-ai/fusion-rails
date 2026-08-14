# frozen_string_literal: true

module FusionAgent
  # Wires the gem's app/ tree into the host, following FusionRails::Railtie exactly:
  # a Railtie rather than an Engine, so Fusion::Agent:: classes autoload in the
  # host's own namespace and any file can be shadowed by one at the same logical
  # path. The host's model folder stays empty of machinery — like Active Storage,
  # the engagement engine is present in the runtime and absent from the tree.
  class Railtie < Rails::Railtie
    GEM_ROOT = File.expand_path("../..", __dir__)
    APP_PATH = File.join(GEM_ROOT, "app")

    # Settings hang off Rails' own config object, so an application never has to
    # name a constant of ours at boot — initializers run before Zeitwerk can
    # resolve Fusion::Agent.
    config.fusion_agent = ActiveSupport::OrderedOptions.new

    initializer "fusion_agent.defaults" do |app|
      app.config.fusion_agent.gemini_api_key ||= ENV["GEMINI_API_KEY"]
      # The model engagements fall back to when neither the engagement nor the agent
      # chooses one — also what the library's own agents (researcher, judge, editor)
      # pin themselves to.
      app.config.fusion_agent.default_model ||= ENV["DEFAULT_AGENT_MODEL"]
    end

    initializer "fusion_agent.autoload_paths", before: :set_autoload_paths do |app|
      %w[controllers models helpers jobs].each do |subdir|
        app.config.autoload_paths << File.join(APP_PATH, subdir)
      end
    end

    # Appended, not prepended: an application that puts its own file at the same
    # logical path — its own engagement show page, its own bubble partial — wins.
    initializer "fusion_agent.view_paths" do
      ActiveSupport.on_load(:action_controller_base) do
        append_view_path File.join(APP_PATH, "views")
      end
    end

    initializer "fusion_agent.helpers" do
      ActiveSupport.on_load(:action_controller_base) do
        helper Fusion::Agent::EngagementsHelper
        helper Fusion::Agent::MessagesHelper
      end
    end

    initializer "fusion_agent.assets" do |app|
      app.config.assets.paths << File.join(APP_PATH, "javascript")
    end

    # Merged before importmap-rails builds the map, so the gem's Stimulus
    # controllers are pinned under the same "controllers" namespace the host's
    # eagerLoadControllersFrom already walks. Nothing is needed in the host.
    initializer "fusion_agent.importmap", before: "importmap" do |app|
      app.config.importmap.paths << File.join(GEM_ROOT, "config", "importmap.rb")
    end

    rake_tasks do
      load File.join(GEM_ROOT, "lib", "tasks", "fusion_agent.rake")
    end

    # Said once at boot, in development only: `bundle update` moves the gem's
    # skills and leaves the installed copies where they were.
    config.after_initialize do
      FusionAgentSkills.warn_if_installed_skills_are_behind(Rails.root) if Rails.env.development?
    end
  end
end
