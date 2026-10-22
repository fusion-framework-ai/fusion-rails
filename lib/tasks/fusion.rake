# bin/rails fusion:update, after `bundle update fusion-rails fusion-agent`, on the
# model of Rails' app:update.
namespace :fusion do
  desc "Print the upgrading steps since this application's last update, then reinstall the usage rules"
  task update: :environment do
    require "fusion_rails/update"

    puts FusionRails::Update.new(Rails.root.to_s, from: ENV["FROM"]).report
    # An application made with --skip-claude-rules chose to have no rules.
    Rails::Command.invoke :generate, [ "fusion_skills:install" ] if FusionSkills.installed_manifest(Rails.root.to_s)
  end
end
