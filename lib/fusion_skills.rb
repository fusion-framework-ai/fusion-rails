# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"

# One registry for every skill any fusion gem ships. A gem's whole surface is one
# line next to its requires:
#
#   FusionSkills.register "fusion-agent", File.expand_path("../skills", __dir__),
#     version: FusionAgent::VERSION
#
# and the app's is one command — `bin/rails fusion_skills:install` — which installs
# everything the bundle registered into `.claude/skills/`, records one manifest,
# and warns once at boot in development when the installed copies fall behind.
#
# A gem can also register usage rules, Claude Code rule files (`rules:`), which load
# without the model choosing them: each gem's folder is copied to
# `.claude/rules/<gem>/`, and one index, `.claude/rules/fusion-rails.md`, is
# assembled from every gem's `INDEX.md`, after the `PRECEDENCE.md` one gem ships.
# A gem whose rules add to the others without overriding them registers
# `layer: :delivery`, and its index comes last, marked so.
#
# The manifest is what lets an upgrade tell the two reasons an installed file
# differs from the gem apart: the gem moving ahead is ordinary and safe to
# overwrite; somebody editing the skill in the app is not, and is the thing worth
# stopping for. Skills are edited in their gem, never in the app.
module FusionSkills
  SKILLS_DIRECTORY = ".claude/skills"
  RULES_DIRECTORY = ".claude/rules"
  INDEX = ".claude/rules/fusion-rails.md"
  MANIFEST = ".claude/.fusion-skills-manifest.json"

  # In a gem's rules folder, these two assemble the index and are not copied.
  INDEX_SOURCE = "INDEX.md"
  PRECEDENCE_SOURCE = "PRECEDENCE.md"

  # The per-set manifests this registry replaced. Read once for edit-protection
  # continuity, deleted after the first unified install writes their successor.
  LEGACY_MANIFESTS = %w[
    .claude/.fusion-rails-skills-manifest.json
    .claude/.fusion-delivery-skills-manifest.json
    .claude/.fusion-agent-skills-manifest.json
  ].freeze

  def self.sources = @sources ||= {}

  def self.register(gem_name, path, version:, rules: nil, layer: :fusion)
    sources[gem_name] = { path: path, version: version, rules: rules, layer: layer }
  end

  # The gems that ship rules, the public ones first, each in registration order.
  def self.rules_sources
    with_rules = sources.select { |_, source| source[:rules] && Dir.exist?(source[:rules]) }
    with_rules.sort_by.with_index { |(_, source), position| [ source[:layer] == :delivery ? 1 : 0, position ] }.to_h
  end

  def self.rule_gems = rules_sources.keys

  # A gem's rule files, relative to its folder, less the two that build the index.
  def self.rule_files(gem_name)
    folder = rules_sources.fetch(gem_name)[:rules]
    Dir.glob("**/*.md", base: folder).sort - [ INDEX_SOURCE, PRECEDENCE_SOURCE ]
  end

  # The one always-loaded file: the precedence, then every gem's index. nil when no
  # bundled gem ships rules.
  def self.assembled_index
    return if rules_sources.empty?

    precedence = rules_sources.values.map { |source| File.join(source[:rules], PRECEDENCE_SOURCE) }.find { |path| File.exist?(path) }
    sections = rules_sources.filter_map do |gem_name, source|
      index = File.join(source[:rules], INDEX_SOURCE)
      next unless File.exist?(index)

      heading = source[:layer] == :delivery ? "## #{gem_name}: adds to the rules above, never overrides them" : "## #{gem_name}"
      "#{heading}\n\n#{File.read(index).strip}\n"
    end

    [ "<!-- Written by bin/rails fusion_skills:install from the bundled fusion gems. " \
      "Edits here are lost on the next install. -->\n",
      (File.read(precedence).strip + "\n" if precedence),
      *sections ].compact.join("\n")
  end

  # Every registered skill, with the one rule the union imposes: a skill name is
  # provided by exactly one gem. Two gems shipping the same directory name is a
  # packaging bug, and installing whichever won the load order would hide it.
  def self.paths_by_skill
    sources.each_with_object({}) do |(gem_name, source), map|
      next unless Dir.exist?(source[:path])

      Dir.children(source[:path]).sort.each do |skill|
        path = File.join(source[:path], skill)
        next unless File.directory?(path) && installable?(path)

        if map.key?(skill)
          raise ArgumentError, "both #{map[skill][:gem]} and #{gem_name} ship a skill named #{skill}"
        end
        map[skill] = { gem: gem_name, path: path }
      end
    end
  end

  def self.skill_names = paths_by_skill.keys.sort

  # A skill for the gem's own repository, such as the one for writing its guides,
  # says `install: false` in its front matter and is not installed anywhere.
  def self.installable?(path)
    skill = File.join(path, "SKILL.md")
    return true unless File.exist?(skill)

    front_matter = File.read(skill)[/\A---\n(.*?)\n---/m, 1].to_s
    !front_matter.match?(/^install:\s*false\s*$/)
  end

  def self.path_for(skill) = paths_by_skill.fetch(skill)[:path]

  # Installed files whose content differs from the registered gems'. Only files
  # present in both are compared: one missing locally is a new install, and one
  # present locally but absent from every gem is somebody's own skill, which is
  # none of our business.
  def self.drifted_files(root, names = skill_names)
    names.flat_map do |skill|
      source = path_for(skill)

      Dir.glob("**/*", base: source).filter_map do |entry|
        from = File.join(source, entry)
        next unless File.file?(from)

        to = File.join(root, SKILLS_DIRECTORY, skill, entry)
        next unless File.exist?(to)

        File.join(SKILLS_DIRECTORY, skill, entry) if File.read(to) != File.read(from)
      end
    end
  end

  def self.missing_skills(root)
    skill_names.reject { |skill| Dir.exist?(File.join(root, SKILLS_DIRECTORY, skill)) }
  end

  def self.manifest_path(root) = File.join(root, MANIFEST)

  # What the last install wrote — the unified manifest, or the per-set manifests
  # a pre-registry install left behind, merged. Either way the answer is the same
  # shape: skill => { file => digest }.
  def self.installed_manifest(root)
    read_manifest(manifest_path(root)) || legacy_manifest(root)
  end

  def self.legacy_manifest(root)
    files = LEGACY_MANIFESTS.filter_map { |path| read_manifest(File.join(root, path)) }
    files.reduce(nil) { |merged, manifest| (merged || {}).merge(manifest) }
  end

  def self.read_manifest(path)
    read_full_manifest(path)&.dig("files")
  end
  private_class_method :read_manifest

  def self.read_full_manifest(path)
    return nil unless File.exist?(path)

    JSON.parse(File.read(path))
  rescue JSON::ParserError
    nil
  end
  private_class_method :read_full_manifest

  def self.full_manifest(root) = read_full_manifest(manifest_path(root))

  # What the last install put in place that no bundled gem ships now: a skill or a
  # gem's rules dropped upstream. Only what the manifest recorded, so an app's own
  # skills and rules are never touched.
  def self.retired_skills(root)
    ((installed_manifest(root) || {}).keys - skill_names).sort
  end

  def self.retired_rule_gems(root)
    ((full_manifest(root) || {})["rules"] || {}).keys - rule_gems
  end

  def self.rule_digests_for(gem_name)
    folder = rules_sources.fetch(gem_name)[:rules]
    rule_files(gem_name).to_h { |entry| [ entry, Digest::SHA256.file(File.join(folder, entry)).hexdigest ] }
  end

  # Installed rule files, and the index, that differ from what the last install
  # wrote: somebody edited them here.
  def self.locally_edited_rules(root)
    record = full_manifest(root) or return []

    edited = (record["rules"] || {}).flat_map do |gem_name, digests|
      digests.filter_map do |entry, digest|
        path = File.join(root, RULES_DIRECTORY, gem_name, entry)
        File.join(RULES_DIRECTORY, gem_name, entry) if File.exist?(path) && Digest::SHA256.file(path).hexdigest != digest
      end
    end
    index = File.join(root, INDEX)
    edited << INDEX if record["index"] && File.exist?(index) && Digest::SHA256.file(index).hexdigest != record["index"]
    edited
  end

  # Installed rule files, and the index, that are not what the bundled gems ship
  # now: a rule file missing or different, a gem's rules no longer shipped, an index
  # that would assemble differently. Only for an app that installed the rules.
  def self.stale_rules(root)
    record = full_manifest(root)
    return [] unless record&.key?("rules")

    stale = rule_gems.flat_map do |gem_name|
      folder = rules_sources.fetch(gem_name)[:rules]
      rule_files(gem_name).filter_map do |entry|
        installed = File.join(root, RULES_DIRECTORY, gem_name, entry)
        next if File.exist?(installed) && File.read(installed) == File.read(File.join(folder, entry))

        File.join(RULES_DIRECTORY, gem_name, entry)
      end
    end
    stale += retired_rule_gems(root).map { |gem_name| File.join(RULES_DIRECTORY, gem_name) }

    index = File.join(root, INDEX)
    stale << INDEX unless File.exist?(index) ? File.read(index) == assembled_index : assembled_index.nil?
    stale
  end

  # Everything installed that the bundled gems have moved past: skills and usage
  # rules. Empty for an app that never installed them.
  def self.out_of_date(root)
    return [] unless installed_manifest(root)

    (drifted_files(root) + missing_skills(root).map { |skill| File.join(SKILLS_DIRECTORY, skill) } + stale_rules(root)).uniq
  end

  # Merged, never replaced: `--only` installs a subset, and rewriting the whole
  # record from that subset would erase what is known about every other skill.
  # Writing the unified manifest retires any per-set predecessors.
  def self.write_manifest(root, names = skill_names, rules: false)
    record = full_manifest(root) || {}
    files = (record["files"] || legacy_manifest(root) || {}).merge(names.to_h { |skill| [ skill, digests_for(skill) ] })
    files = files.slice(*(files.keys - retired_skills(root))) if rules

    contents = { "sources" => sources.transform_values { |source| source[:version] }, "files" => files }
    if rules
      contents["rules"] = rule_gems.to_h { |gem_name| [ gem_name, rule_digests_for(gem_name) ] }
      contents["index"] = (index = assembled_index) && Digest::SHA256.hexdigest(index)
    else
      contents.merge!(record.slice("rules", "index"))
    end

    FileUtils.mkdir_p(File.dirname(manifest_path(root)))
    File.write(manifest_path(root), JSON.pretty_generate(contents) + "\n")

    LEGACY_MANIFESTS.each { |path| FileUtils.rm_f(File.join(root, path)) }
  end

  # Installed files that differ from what the last install wrote — somebody edited
  # them here. Anything absent from the manifest is not judged: it was installed
  # by a version that kept no record of it.
  def self.locally_edited(root, names = skill_names)
    recorded = installed_manifest(root) or return []

    names.flat_map do |skill|
      (recorded[skill] || {}).filter_map do |entry, digest|
        path = File.join(root, SKILLS_DIRECTORY, skill, entry)
        next unless File.exist?(path)

        File.join(SKILLS_DIRECTORY, skill, entry) if Digest::SHA256.file(path).hexdigest != digest
      end
    end
  end

  def self.digests_for(skill)
    source = path_for(skill)

    Dir.glob("**/*", base: source).each_with_object({}) do |entry, digests|
      from = File.join(source, entry)
      digests[entry] = Digest::SHA256.file(from).hexdigest if File.file?(from)
    end
  end

  # Said once at boot, in development only. `bundle update` moves the gems and
  # leaves the installed copies where they were, and without this nothing
  # anywhere would say so — which is the failure this registry exists to stop,
  # one level up.
  def self.warn_if_installed_skills_are_behind(root)
    # An app that never installed, such as one made with --skip-claude-rules, is
    # not behind: it chose not to have them.
    stale = out_of_date(root)
    return if stale.empty?

    warn "[fusion-skills] #{stale.size} installed #{stale.size == 1 ? 'file is' : 'files are'} behind the bundled gems. " \
         "Run: bin/rails fusion:update"
  end
end
