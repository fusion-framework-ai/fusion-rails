# frozen_string_literal: true

require "fusion_rails/version"
require "fusion_rails/deprecator"
require "fusion_rails/mail_theme"
require "fusion_rails/sensitive_attributes"

# A declared dependency the gem's own code (FusionHelper's markdown) reaches for at
# load time — required here rather than left to the host's Bundler.require.
require "redcarpet"

# Each capability keeps the module it had as a standalone gem; consolidation moved
# the files, not the names. Unifying them under one namespace is a later pass.
require "fusion_uuid_keys"
require "fusion_money"
require "fusion_policy"

# The skills registry: every fusion gem registers its skills and usage rules here,
# and one installer (`bin/rails fusion_skills:install`) serves the whole bundle.
# fusion-rails ships the usage rules for Rails and Fusion, and the precedence.
require "fusion_skills"
FusionSkills.register "fusion-rails", File.expand_path("../skills", __dir__),
  version: FusionRails::VERSION, rules: File.expand_path("../rules", __dir__)

require "fusion_esbuild"

if defined?(Rails::Railtie)
  require "fusion_rails/railtie"
  # The sign-in page's Google button and callback. A host's Bundler.require loads
  # only its own Gemfile's gems, not their dependencies, so the engine is loaded here.
  require "google_sign_in"
end

module FusionRails
  # Loaded when first named, once Active Record is there.
  autoload :Dataset, "fusion_rails/dataset"

  # The logo as a file on disk, for the one reader that cannot use the partial: email,
  # which carries no stylesheet and so cannot colour an inline svg. Mailers attach the
  # logo rather than link to it, so a path is what they need — an asset URL would be a
  # request the reader's client may never make.
  #
  # An application's own wins, the way its views do: put the raster at
  # app/assets/images/logo.png — `bin/rails fusion_logo:rasterize` draws it from the
  # same partial the pages render — and email wears the brand the rest of the app
  # already does. Until then it is the fusion mark.
  def self.logo_raster
    app_raster = Rails.root&.join("app/assets/images/logo.png") if defined?(Rails.root)
    return app_raster.to_s if app_raster&.exist?

    File.expand_path("../app/assets/images/fusion-logo.png", __dir__)
  end

  # A fingerprint of the code that draws Fusion's pages, for the key of each cached row.
  # Rails' template digest sees only the templates a view renders by name, not a badge or
  # a cell a helper draws, so without it a row stays as an older Fusion drew it until its
  # record changes.
  def self.views_digest
    @views_digest ||= Digest::SHA256.hexdigest(
      Dir[File.expand_path("../app/{views,helpers,models/auto}/**/*.{erb,rb}", __dir__)].sort.map { |path| File.read(path) }.join
    ).first(12)
  end
end
