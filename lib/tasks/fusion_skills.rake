# The front door — `bin/rails fusion_skills:install`, no `g` — wrapping the
# generator, which stays testable and composable from fusion_rails:install.
namespace :fusion_skills do
  desc "Install every bundled fusion gem's usage rules and skills into .claude/"
  task install: :environment do
    Rails::Command.invoke :generate, [ "fusion_skills:install" ]
  end
end
