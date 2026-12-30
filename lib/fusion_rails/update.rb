# frozen_string_literal: true

require "fusion_rails/changelog"
require "fusion_skills"

module FusionRails
  # What `bin/rails fusion:update` prints: for each bundled fusion gem, the upgrading
  # steps from the version the application was on to the version it now runs. The
  # version it was on is the one the last `fusion_skills:install` recorded, unless
  # FROM gives it.
  class Update
    GEMS = %w[ fusion-rails fusion-agent fusion-mcp ].freeze

    def initialize(root, from: nil, specs: Gem.loaded_specs)
      @root = root
      @from = from
      @specs = specs
    end

    def report
      GEMS.filter_map { |name| (spec = @specs[name]) && report_for(name, spec) }.join("\n")
    end

    private
      def report_for(name, spec)
        to = spec.version
        from = @from || recorded_versions[name]
        return "#{name} #{to}: no record of the version this application was on. Give it: bin/rails fusion:update FROM=0.1.0\n" unless from
        return "#{name} #{to}: this application recorded #{from}, which is later. Give the version it was on: bin/rails fusion:update FROM=0.1.0\n" if Gem::Version.new(from) > to

        steps = Changelog.new(File.join(spec.full_gem_path, "CHANGELOG.md")).upgrading(from: from, to: to)
        return "#{name} #{from} → #{to}: no upgrading steps.\n" if steps.empty?

        "#{name} #{from} → #{to}\n\n" + steps.map { |version, body| "Upgrading to #{version}:\n\n#{body}\n" }.join("\n")
      end

      def recorded_versions = FusionSkills.full_manifest(@root)&.dig("sources") || {}
  end
end
