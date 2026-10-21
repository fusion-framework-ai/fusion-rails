# The front door — `bin/rails fusion_esbuild:install`, no `g` — wrapping the
# generator, and the task the application's build runs before esbuild.
namespace :fusion_esbuild do
  desc "Bundle the application's JavaScript with esbuild in place of the import map, keeping Fusion's Stimulus controllers"
  task install: :environment do
    Rails::Command.invoke :generate, [ "fusion_esbuild:install" ]
  end

  desc "Write app/javascript/fusion/controllers.js, which registers the Stimulus controllers Fusion's gems pin"
  task controllers: :environment do
    FusionEsbuild.write_controllers(Rails.application.importmap, root: Rails.root.to_s)
  end
end
