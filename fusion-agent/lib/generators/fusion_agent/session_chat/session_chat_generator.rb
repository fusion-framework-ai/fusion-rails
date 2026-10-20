# frozen_string_literal: true

require "rails/generators"

module FusionAgent
  # Scaffolds the session/user-level chat: a SessionAgent persona,
  # the fifteen-line declaration block on User, the chat page on sessions#show,
  # the thread list, and the navbar toggle. Everything lands in the app and is the
  # app's to grow — which resources the assistant reaches is the app's call, so it
  # is this generator's argument:
  #
  #   bin/rails fusion_agent:session_chat people organizations projects
  #
  # Front door: `bin/rails fusion_agent:session_chat` (resources default to none —
  # add grants to User and tools to the agent as the app grows them).
  class SessionChatGenerator < Rails::Generators::Base
    source_root File.expand_path("templates", __dir__)

    argument :resources, type: :array, default: [],
      desc: "Plural resource names the assistant may find and propose (e.g. people projects)"

    # An app installed before agents moved to app/agents has no ApplicationAgent.
    def copy_session_agent
      copy_file File.expand_path("../install/templates/agents/application_agent.rb", __dir__),
        "app/agents/application_agent.rb", skip: true
      template "agents/session_agent.rb.erb", "app/agents/session_agent.rb"
    end

    def declare_user_conversational
      user_model = File.join(destination_root, "app/models/user.rb")
      unless File.exist?(user_model)
        say_status :skip, "app/models/user.rb not found — add the Conversational block by hand", :yellow
        return
      end
      return if File.read(user_model).include?("Fusion::Agent::Conversational")

      inject_into_file "app/models/user.rb", after: "class User < ApplicationRecord\n" do
        grants = resources.any? ? "\n  provides_agent_tool_crud_access_to #{resources.map { |r| ":#{r}" }.join(', ')}" : ""
        <<-RUBY
  # The session chat (see the fusion-agent guide): this user converses with the
  # session agent, reaching only what they may see.
  include Fusion::Agent::Conversational
  converses_with SessionAgent#{grants}

  # Record policy is administration; chats are not — a user's conversations are
  # theirs alone.
  def conversation_visible_to?(viewer) = viewer == self
  def conversation_editable_by?(viewer) = viewer == self

  # The engager-seam contract (Fusion::Agent.default_tool_scope scopes tools to
  # engager.user).
  def user = self

        RUBY
      end
    end

    # The chat page is the session's own show — found-or-started lazily (an empty
    # engagement costs no tokens).
    def add_sessions_show
      controller = File.join(destination_root, "app/controllers/sessions_controller.rb")
      unless File.exist?(controller)
        say_status :skip, "app/controllers/sessions_controller.rb not found — add a show action by hand", :yellow
        return
      end
      content = File.read(controller)
      return if content.include?("start_conversation!")

      # fusion_user gave the controller `layout "auth", only: %i[ new create ]`. A
      # second layout call replaces the first, so with that line left in place the
      # chat page would fall to the application layout; the lambda below covers both.
      gsub_file "app/controllers/sessions_controller.rb", /^[ \t]*layout "auth", only: %i\[ new create \]\n/, ""

      inject_into_file "app/controllers/sessions_controller.rb",
        after: "class SessionsController < ApplicationController\n" do
        <<-RUBY
  # The asking for the show gate below — a no-op where the app already
  # authorizes app-wide. It brings a verification net over every rendering
  # action; the sign-in surface is exempted from it further down.
  include FusionPolicy::Authorizable

  # The chat page wears the app chrome; auth stays chromeless (one `layout` call —
  # a second clobbers the first).
  layout -> { action_name == "show" ? "auto" : "auth" }

  # The chat page shows the user's latest conversation thread — found-or-started
  # lazily (an empty engagement costs no tokens; a concluded latest rolls into a
  # fresh one). Past threads live at conversations_path.
  def show
    authorize! Current.user, action: :conversation_visible_to
    @engagement = Current.user.start_conversation!
  end

        RUBY
      end
    end

    # Authorizable's after_action asks that every rendering action ran a check.
    # The sign-in surface renders with nobody to authorize, and the app's
    # allow_unauthenticated_access skips only the authentication before_action —
    # so the exemption is spelled out beside it, for the same actions.
    def exempt_sign_in_from_verification
      controller = File.join(destination_root, "app/controllers/sessions_controller.rb")
      return unless File.exist?(controller)
      content = File.read(controller)
      return unless content.include?("FusionPolicy::Authorizable")
      return if content.include?("skip_after_action :verify_fusion_authorization")

      anchor = /^[ \t]*allow_unauthenticated_access\b[^\n]*\n/
      unless content.match?(anchor)
        say_status :skip, "no allow_unauthenticated_access in sessions_controller.rb — " \
          "skip_after_action :verify_fusion_authorization for the sign-in actions by hand", :yellow
        return
      end

      only = content[/allow_unauthenticated_access\b\s*(only:[^\n]*)/, 1]&.strip
      exemption = [ "skip_after_action :verify_fusion_authorization", only ].compact.join(", ")

      inject_into_file "app/controllers/sessions_controller.rb", after: anchor do
        <<-RUBY
  # The sign-in surface has nobody to authorize yet — exempt it from the
  # Authorizable verification net that guards show.
  #{exemption}
        RUBY
      end
    end

    def copy_conversations_controller
      copy_file "controllers/conversations_controller.rb", "app/controllers/conversations_controller.rb"
    end

    def copy_views
      copy_file "views/sessions/show.html.erb", "app/views/sessions/show.html.erb"
      copy_file "views/users/_conversation.html.erb", "app/views/users/_conversation.html.erb"
      copy_file "views/conversations/index.html.erb", "app/views/conversations/index.html.erb"
      copy_file "views/conversations/_switcher.html.erb", "app/views/conversations/_switcher.html.erb"
      copy_file "views/layouts/navbar/_ai_chat.html.erb", "app/views/layouts/navbar/_ai_chat.html.erb"
      # Shadows the gem's bare conversation page, so the user's threads wear the
      # switcher on the generic engagement route too.
      copy_file "views/fusion/agent/engagements/show.html.erb",
        "app/views/fusion/agent/engagements/show.html.erb"
    end

    def add_navbar_button
      navbar = File.join(destination_root, "app/views/layouts/_navbar.html.erb")
      unless File.exist?(navbar)
        say_status :skip, "app/views/layouts/_navbar.html.erb not found — render layouts/navbar/ai_chat where the toggle belongs", :yellow
        return
      end
      content = File.read(navbar)
      return if content.include?("navbar/ai_chat")

      # Both render spellings exist in the wild: an app's own navbar may use the
      # short form, and `fusion new` apps use the partial: form.
      anchor = /^\s*<%= render (?:partial: )?"layouts\/navbar\/user" %>\n/
      unless content.match?(anchor)
        say_status :skip, "no layouts/navbar/user anchor — render layouts/navbar/ai_chat where the toggle belongs", :yellow
        return
      end

      inject_into_file "app/views/layouts/_navbar.html.erb",
        %(    <%= render "layouts/navbar/ai_chat" %>\n), before: anchor
    end

    def draw_routes
      routes = File.join(destination_root, "config/routes.rb")
      return if File.read(routes).include?("resources :conversations")

      inject_into_file "config/routes.rb", after: "Rails.application.routes.draw do\n" do
        <<-RUBY
  # The signed-in user's own AI chat threads: the list, and New — a conversation
  # is just an engagement, so create forks a fresh thread.
  resources :conversations, only: %i[index create]

        RUBY
      end
    end

    # The proof ships with the scaffold. The canary replays a gem-recorded turn
    # through the whole machine (no key needed); the round trip runs this
    # app's own journey live, behind ANTHROPIC_API_KEY.
    def copy_agent_turn_test
      require_conversation_helpers
      copy_file "test/system/agent_turn_test.rb", "test/system/agent_turn_test.rb"
      copy_file "test/vcr_cassettes/fusion_agent/canary.yml",
        "test/vcr_cassettes/fusion_agent/canary.yml"
    end

    def copy_round_trip_test
      if resources.empty?
        say_status :skip, "assistant_round_trip_test — scaffold with resources to get the domain journey", :yellow
        return
      end
      if round_trip_attribute.nil?
        say_status :skip, "assistant_round_trip_test — #{resources.first} has no editable string attribute", :yellow
        return
      end

      template "test/system/assistant_round_trip_test.rb.erb", "test/system/assistant_round_trip_test.rb"
    end

    CI_WORKFLOW = ".github/workflows/ci.yml"
    SYSTEM_TEST_ENV = "      - name: Run System Tests\n        env:\n"
    PROVIDER_KEY = "          ANTHROPIC_API_KEY: ${{ secrets.ANTHROPIC_API_KEY }}\n"

    # The round trip runs in CI only where the key is set, so the secret goes into
    # the system-test step beside the env rails new wrote there. Anchored on that
    # step's header; a workflow shaped differently is told, not rewritten.
    def add_provider_key_to_ci
      return unless File.exist?(File.join(destination_root, "test/system/assistant_round_trip_test.rb"))
      return unless File.exist?(File.join(destination_root, CI_WORKFLOW))

      workflow = File.read(File.join(destination_root, CI_WORKFLOW))
      return if workflow.include?("ANTHROPIC_API_KEY")

      if workflow.include?(SYSTEM_TEST_ENV)
        inject_into_file CI_WORKFLOW, PROVIDER_KEY, after: SYSTEM_TEST_ENV
      else
        say_status :next, "add #{PROVIDER_KEY.strip} to the system-test step's env in #{CI_WORKFLOW}", :yellow
      end
    end

    def report
      say_status :next, "the chat lives at session_path (sessions#show); " \
        "grant more resources on User and tools on SessionAgent as the app grows", :green
      say_status :next, "run the shipped system tests — the canary replays keyless; " \
        "the round trip runs live where ANTHROPIC_API_KEY is set and skips elsewhere", :green
    end

    private
      # The shipped tests speak to the pane through submit_agent_message and
      # assert_agent_response_contains, which come from the gem: one require in the
      # test helper, once.
      def require_conversation_helpers
        helper = File.join(destination_root, "test/test_helper.rb")
        return unless File.exist?(helper)
        return if File.read(helper).include?('require "fusion_agent/testing"')

        append_to_file "test/test_helper.rb", %(
require "fusion_agent/testing"
)
      end

      # The attribute the round trip edits: a plain string the resource's own form
      # permits — the same filter that bounds what a proposal can pre-fill. A
      # contact-shaped field first, so the recorded journey reads like a real edit.
      def round_trip_attribute
        model = resources.first.classify.constantize
        strings = Fusion::Agent::Conversational.form_attributes_for(resources.first).select do |attribute|
          model.columns_hash[attribute.to_s]&.type == :string && !attribute.to_s.end_with?("_id")
        end
        strings.find { |attribute| attribute.to_s.match?(/telephone|phone|mobile/) } || strings.first
      end
  end
end
