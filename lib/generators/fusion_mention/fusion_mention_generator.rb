# frozen_string_literal: true

require "rails/generators"

class FusionMentionGenerator < Rails::Generators::Base
  source_root File.expand_path("templates", __dir__)

  def copy_token_model
    copy_file "models/fusion/mention/token.rb", "app/models/fusion/mention/token.rb"
  end

  def copy_mentions_helper
    copy_file "helpers/mentions_helper.rb", "app/helpers/mentions_helper.rb"
  end

  def copy_chip_view
    copy_file "views/mentions/_chip.html.erb", "app/views/mentions/_chip.html.erb"
  end
end
