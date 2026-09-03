# frozen_string_literal: true

require "test_helper"
require "rails/generators"
require "rails/generators/testing/behavior"
require "rails/generators/testing/assertions"
require "generators/fusion_agent/session_chat/session_chat_generator"

class SessionChatGeneratorTest < Rails::Generators::TestCase
  tests FusionAgent::SessionChatGenerator
  destination File.expand_path("../tmp/session_chat", __dir__)

  setup do
    prepare_destination
    %w[ app/models app/controllers app/views/layouts config ].each do |dir|
      FileUtils.mkdir_p(File.join(destination_root, dir))
    end
    write "app/models/user.rb", "class User < ApplicationRecord\nend\n"
    write "config/routes.rb", "Rails.application.routes.draw do\nend\n"
    write "app/views/layouts/_navbar.html.erb", %(    <%= render "layouts/navbar/user" %>\n)
  end

  test "exempts the sign-in actions from the verification net, beside allow_unauthenticated_access" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller

    run_generator

    assert_file "app/controllers/sessions_controller.rb" do |controller|
      assert_match(/include FusionPolicy::Authorizable/, controller)
      assert_match(
        /^  allow_unauthenticated_access only: %i\[ new create \]\n(?:  #[^\n]*\n)*  skip_after_action :verify_fusion_authorization, only: %i\[ new create \]\n/,
        controller
      )
    end
  end

  test "an unqualified allow_unauthenticated_access gets an unqualified exemption" do
    write "app/controllers/sessions_controller.rb",
      scaffold_sessions_controller.sub("allow_unauthenticated_access only: %i[ new create ]", "allow_unauthenticated_access")

    run_generator

    assert_file "app/controllers/sessions_controller.rb", /^  skip_after_action :verify_fusion_authorization\n/
  end

  test "re-running over a chat scaffolded before the exemption adds it once" do
    write "app/controllers/sessions_controller.rb", scaffold_sessions_controller.sub(
      "class SessionsController < ApplicationController\n",
      "class SessionsController < ApplicationController\n  include FusionPolicy::Authorizable\n\n" \
      "  def show\n    @engagement = Current.user.start_conversation!\n  end\n\n"
    )

    run_generator
    run_generator

    assert_file "app/controllers/sessions_controller.rb" do |controller|
      assert_equal 1, controller.scan("skip_after_action :verify_fusion_authorization").size
      assert_equal 1, controller.scan("start_conversation!").size
    end
  end

  test "says so when there is no allow_unauthenticated_access to sit beside" do
    write "app/controllers/sessions_controller.rb",
      scaffold_sessions_controller.sub("  allow_unauthenticated_access only: %i[ new create ]\n", "")

    output = run_generator

    assert_match(/by hand/, output)
    assert_file "app/controllers/sessions_controller.rb" do |controller|
      assert_no_match(/skip_after_action/, controller)
    end
  end

  private
    def write(path, content)
      File.write(File.join(destination_root, path), content)
    end

    # The sessions controller as `fusion new` ships it.
    def scaffold_sessions_controller
      <<~RUBY
        class SessionsController < ApplicationController
          layout "auth", only: %i[ new create ]
          allow_unauthenticated_access only: %i[ new create ]
          rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_path, alert: "Try again later." }

          def new
            @open_panel = params[:panel]
          end

          def destroy
            terminate_session
            redirect_to new_session_path, status: :see_other
          end
        end
      RUBY
    end
end
