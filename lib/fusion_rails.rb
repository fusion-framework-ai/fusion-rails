# frozen_string_literal: true

require "fusion_rails/version"

# A declared dependency the gem's own code (FusionHelper's markdown) reaches for at
# load time — required here rather than left to the host's Bundler.require.
require "redcarpet"

# Each capability keeps the module it had as a standalone gem; consolidation moved
# the files, not the names. Unifying them under one namespace is a later pass.
require "fusion_uuid_keys"
require "fusion_money"
require "fusion_policy"

# The skills registry: every fusion gem that ships skills registers them here,
# and one installer (`bin/rails fusion_skills:install`) serves the whole bundle.
require "fusion_skills"
FusionSkills.register "fusion-rails", File.expand_path("../skills", __dir__),
  version: FusionRails::VERSION

require "fusion_rails/railtie" if defined?(Rails::Railtie)

module FusionRails
  # The fusion mark as a file on disk, for the one reader that cannot use the partial:
  # email, which carries no stylesheet and so cannot colour an inline svg. Mailers
  # attach the mark rather than link to it, so a path is what they need — an asset URL
  # would be a request the reader's client may never make.
  # Redrawn from the partial by `bin/rails fusion_logo:rasterise`.
  def self.logo_raster
    File.expand_path("../app/assets/images/fusion-logo.png", __dir__)
  end
end
