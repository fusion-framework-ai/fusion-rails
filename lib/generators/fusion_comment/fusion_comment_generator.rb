# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"
require "generators/fusion_rails/kept_migrations"
require "generators/fusion_rails/user_concerns"

class FusionCommentGenerator < Rails::Generators::Base
  include ActiveRecord::Generators::Migration
  include FusionRails::KeptMigrations
  include FusionRails::UserConcerns

  LAYOUTS = %w[ application auto ].map { |name| "app/views/layouts/#{name}.html.erb" }.freeze
  APP_STYLESHEETS_TAG = %(<%= stylesheet_link_tag :app, "data-turbo-track": "reload" %>)
  LEXXY_STYLESHEET_TAG = %(<%= stylesheet_link_tag "lexxy", "data-turbo-track": "reload" %>)
  THEME_PICKER = %(<%= render "layouts/theme_picker" %>)

  source_root File.expand_path("templates", __dir__)

  # A comment is written in Lexxy, and Active Storage needs image_processing to
  # show an attached image at a size that fits the comment.
  def add_gems
    gemfile = File.read(File.join(destination_root, "Gemfile"))
    gem "lexxy", "~> 1.0" unless gemfile.include?(%(gem "lexxy"))
    uncomment_lines "Gemfile", /gem "image_processing"/
    # The generator runs inside the bundle as it was, which has no lexxy, and a
    # command it starts would load that bundle first and stop there.
    Bundler.with_unbundled_env { run "bundle install --quiet" }
  end

  # Not action_text:install, which also adds Trix.
  def install_active_storage_and_action_text
    rails_command "active_storage:install" unless table_installed?("active_storage", "active_storage_attachments")
    rails_command "action_text:install:migrations" unless table_installed?("action_text", "action_text_rich_texts")
  end

  def load_lexxy
    if bundles_javascript?
      run "yarn add @37signals/lexxy @rails/activestorage"
      append_once "app/javascript/application.js", %(import "@37signals/lexxy"\n)
    else
      append_once "config/importmap.rb", %(pin "lexxy", to: "lexxy.min.js"\n)
      append_once "config/importmap.rb", %(pin "@rails/activestorage", to: "activestorage.esm.js"\n)
      append_once "app/javascript/application.js", %(import "lexxy"\n)
    end
  end

  # Before the application's own stylesheets, so lexxy_theme.css overrides Lexxy's colors.
  def link_the_lexxy_stylesheet
    LAYOUTS.each do |layout|
      path = File.join(destination_root, layout)
      next if !File.exist?(path) || File.read(path).include?(LEXXY_STYLESHEET_TAG)

      gsub_file layout, /^([ \t]*)#{Regexp.escape(APP_STYLESHEETS_TAG)}/, "\\1#{LEXXY_STYLESHEET_TAG}\n\\0"
    end
  end

  def copy_rich_text_views
    copy_file "assets/stylesheets/lexxy_theme.css", "app/assets/stylesheets/lexxy_theme.css"
    copy_file "views/layouts/action_text/contents/_content.html.erb", "app/views/layouts/action_text/contents/_content.html.erb"
    # An application that already uses Action Text may have made this partial its own.
    blob = "app/views/active_storage/blobs/_blob.html.erb"
    copy_file "views/active_storage/blobs/_blob.html.erb", blob unless File.exist?(File.join(destination_root, blob))
  end

  def copy_models
    copy_file "models/comment.rb", "app/models/comment.rb"
    copy_file "models/comment/mentions.rb", "app/models/comment/mentions.rb"
    copy_file "models/concerns/commentable.rb", "app/models/concerns/commentable.rb"
    copy_file "models/mention.rb", "app/models/mention.rb"
    copy_file "models/mention/readable.rb", "app/models/mention/readable.rb"
  end

  def make_users_mentionable
    copy_file "models/user/mentionable.rb", "app/models/user/mentionable.rb"
    include_user_concern "Mentionable"
  end

  # The comment auto controller reaches its records through the signed-in user.
  def inject_comments_association_into_user
    return if user_declares?("has_many :comments")

    inject_into_user "  has_many :comments, dependent: :nullify\n"
  end

  def copy_mention_controllers
    %w[ users readings bulk_readings ].each do |name|
      copy_file "controllers/mentions/#{name}_controller.rb", "app/controllers/mentions/#{name}_controller.rb"
    end
  end

  def add_mention_routes
    routes = "config/routes.rb"
    return if File.read(File.join(destination_root, routes)).include?("namespace :mentions")

    inject_into_file routes, after: "Rails.application.routes.draw do\n" do
      <<-RUBY
  resources :mentions, only: [] do
    resource :reading, only: :create, module: :mentions
  end
  namespace :mentions do
    resources :users, only: :index
    resource :bulk_reading, only: :create
  end

      RUBY
    end
  end

  # The chip a mention shows its author and its record as. An application with an
  # agent has it already.
  def install_record_chips
    rails_command "generate fusion_mention" unless File.exist?(File.join(destination_root, "app/helpers/mentions_helper.rb"))
  end

  def copy_helper
    copy_file "helpers/comments_helper.rb", "app/helpers/comments_helper.rb"
  end

  def copy_mention_mailer
    copy_file "mailers/mention_mailer.rb", "app/mailers/mention_mailer.rb"
    copy_file "views/mention_mailer/mentioned.html.erb", "app/views/mention_mailer/mentioned.html.erb"
    copy_file "views/mention_mailer/mentioned.text.erb", "app/views/mention_mailer/mentioned.text.erb"
    copy_file "test/mailers/previews/mention_mailer_preview.rb", "test/mailers/previews/mention_mailer_preview.rb"
  end

  # A record's Comments tab is a conversation: these replace the auto views for
  # comments where they are reached under a parent, and fall back to them elsewhere.
  def copy_comment_views
    %w[ _comment.html.erb _collection.html.erb _form.html.erb _mention_prompt.html.erb _tab.html.erb edit.html.erb show.html.erb
        create.turbo_stream.erb update.turbo_stream.erb destroy.turbo_stream.erb ].each do |view|
      copy_file "views/comments/#{view}", "app/views/comments/#{view}"
    end
  end

  def copy_mention_views
    copy_file "views/users/_mention.html.erb", "app/views/users/_mention.html.erb"
    %w[ _bell.html.erb _unread.html.erb _mention.html.erb _summary.html.erb users/index.html.erb ].each do |view|
      copy_file "views/mentions/#{view}", "app/views/mentions/#{view}"
    end
  end

  def show_the_bell_in_the_navbar
    navbar = "app/views/layouts/_navbar.html.erb"
    path = File.join(destination_root, navbar)
    return if !File.exist?(path) || File.read(path).include?(%(render "mentions/bell"))

    if File.read(path).include?(THEME_PICKER)
      gsub_file navbar, /^([ \t]*)#{Regexp.escape(THEME_PICKER)}/, %(\\1<%= render "mentions/bell" if authenticated? %>\n\\0)
    else
      say_status :skipped, %(#{navbar} has no theme picker to put the bell before: add <%= render "mentions/bell" %> to it), :yellow
    end
  end

  def copy_tests
    %w[ models/comment_test.rb models/mention_test.rb integration/comments_test.rb integration/mentions_test.rb
        mailers/mention_mailer_test.rb ].each do |test|
      copy_file "test/#{test}", "test/#{test}"
    end
  end

  def copy_migrations
    migration_template "migration/create_comments.rb.tt", "db/migrate/create_comments.rb"
    migration_template "migration/move_comment_bodies_to_rich_text.rb.tt", "db/migrate/move_comment_bodies_to_rich_text.rb"
    migration_template "migration/create_mentions.rb.tt", "db/migrate/create_mentions.rb"
  end

  private
    def table_installed?(engine, table)
      return true if Dir.glob(File.join(destination_root, "db/migrate/*#{engine}*")).any?

      schema = File.join(destination_root, "db/schema.rb")
      File.exist?(schema) && File.read(schema).include?(table)
    end

    def bundles_javascript?
      File.read(File.join(destination_root, "Gemfile")).include?("jsbundling-rails")
    end

    def append_once(file, line)
      path = File.join(destination_root, file)
      return unless File.exist?(path)

      append_to_file file, line unless File.read(path).include?(line)
    end
end
