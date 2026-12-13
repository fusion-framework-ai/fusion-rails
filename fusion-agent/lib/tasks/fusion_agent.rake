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

  desc "Add the tables an MCP client's OAuth sign-in is kept in"
  task oauth: :environment do
    Rails::Command.invoke :generate, [ "fusion_agent:oauth" ]
  end
end
