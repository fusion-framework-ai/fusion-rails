# The documented front doors — `bin/rails fusion_agent:install`, no `g` — wrapping
# the generators, exactly Active Storage's mechanism. The generators underneath stay
# testable with Rails::Generators::TestCase and composable from fusion_rails:install.
namespace :fusion_agent do
  desc "Install the fusion-agent capability: migration, initializers, model roster, skills"
  task install: :environment do
    Rails::Command.invoke :generate, [ "fusion_agent:install" ]
  end

  desc "Scaffold a session chat: session agent, User declarations, conversations UI"
  task session_chat: :environment do
    # Argless on purpose, like Active Storage's install: rake cannot take bare
    # arguments, and an arg-taking scaffold is what `bin/rails generate` is for.
    # To grant resources in the same stroke, use the generator form:
    #   bin/rails generate fusion_agent:session_chat organizations people
    Rails::Command.invoke :generate, [ "fusion_agent:session_chat" ]
  end

  desc "Rebuild the Tailwind safelist from this gem's own views and JavaScript"
  task :safelist do
    gem_root = File.expand_path("../..", __dir__)
    sources = Dir[File.join(gem_root, "app/views/**/*.erb")] +
               Dir[File.join(gem_root, "app/helpers/**/*.rb")] +
               Dir[File.join(gem_root, "app/javascript/controllers/*.js")]
    target = File.join(gem_root, "lib/generators/fusion_agent/install/templates/fusion-agent.html")

    body = sources.sort.map { |file| "#{File.read(file)}\n" }.join

    File.write(target, <<~HTML)
      <!--
        Tailwind safelist for fusion-agent.

        Tailwind finds utility classes by scanning source files, and this gem's views
        live outside the application they style, so nothing in them would be generated.
        This file is those views, concatenated, copied into the app by the install
        generator and never rendered — it exists only to be scanned.

        Rebuild with: bin/rails fusion_agent:safelist
        Do not edit by hand.
      -->
      #{body}
    HTML

    puts "Wrote #{sources.size} sources to #{target.sub("#{gem_root}/", "")}"
  end
end
