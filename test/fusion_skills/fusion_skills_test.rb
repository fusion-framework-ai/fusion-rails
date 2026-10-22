require "test_helper"
require "fusion_skills"
require "tmpdir"

class FusionSkillsTest < ActiveSupport::TestCase
  # The registry under test gets its own sources; the real gems' registrations
  # are restored afterwards so other suites see the world as it was.
  setup do
    @real_sources = FusionSkills.sources.dup
    FusionSkills.sources.clear
  end

  teardown do
    FusionSkills.sources.clear
    FusionSkills.sources.merge!(@real_sources)
  end

  test "registered gems' skills union, sorted, each knowing its source" do
    within_gems("alpha" => %w[dhh verify], "beta" => %w[loading]) do
      assert_equal %w[dhh loading verify], FusionSkills.skill_names
      assert FusionSkills.path_for("loading").end_with?("beta_skills/loading")
    end
  end

  test "a skill that says install: false in its front matter stays in its repository" do
    within_gems("alpha" => %w[dhh writing-guides]) do
      File.write(File.join(FusionSkills.sources["alpha"][:path], "writing-guides", "SKILL.md"),
                 "---\nname: writing-guides\ndescription: For the repository.\ninstall: false\n---\n# Writing guides\n")

      assert_equal %w[dhh], FusionSkills.skill_names
    end
  end

  test "two gems shipping the same skill name is refused as a packaging bug" do
    within_gems("alpha" => %w[dhh], "beta" => %w[dhh]) do
      error = assert_raises(ArgumentError) { FusionSkills.skill_names }
      assert_match(/both alpha and beta ship a skill named dhh/, error.message)
    end
  end

  test "the manifest records every source's version and retires the per-set predecessors" do
    within_gems("alpha" => %w[dhh]) do |root|
      legacy = File.join(root, ".claude/.fusion-rails-skills-manifest.json")
      FileUtils.mkdir_p(File.dirname(legacy))
      File.write(legacy, JSON.generate("files" => { "old" => { "SKILL.md" => "abc" } }))

      FusionSkills.write_manifest(root)

      manifest = JSON.parse(File.read(FusionSkills.manifest_path(root)))
      assert_equal({ "alpha" => "1.0" }, manifest["sources"])
      assert manifest["files"].key?("dhh")
      assert_equal({ "SKILL.md" => "abc" }, manifest["files"]["old"],
        "the legacy record folds in, so edit protection survives the transition")
      assert_not File.exist?(legacy), "the per-set manifest is retired"
    end
  end

  test "locally_edited reads legacy manifests when the unified one doesn't exist yet" do
    within_gems("alpha" => %w[dhh]) do |root|
      installed = File.join(root, ".claude/skills/dhh/SKILL.md")
      FileUtils.mkdir_p(File.dirname(installed))
      File.write(installed, "edited words")

      legacy = File.join(root, ".claude/.fusion-agent-skills-manifest.json")
      File.write(legacy, JSON.generate("files" => {
        "dhh" => { "SKILL.md" => Digest::SHA256.hexdigest("original words") } }))

      assert_equal [ ".claude/skills/dhh/SKILL.md" ], FusionSkills.locally_edited(root)
    end
  end

  test "drift is measured against the registered gems, edits against the record" do
    within_gems("alpha" => %w[dhh]) do |root|
      installed = File.join(root, ".claude/skills/dhh/SKILL.md")
      FileUtils.mkdir_p(File.dirname(installed))
      File.write(installed, File.read(File.join(FusionSkills.path_for("dhh"), "SKILL.md")))
      FusionSkills.write_manifest(root)

      assert_empty FusionSkills.drifted_files(root)
      assert_empty FusionSkills.locally_edited(root)

      File.write(File.join(FusionSkills.path_for("dhh"), "SKILL.md"), "the gem moved on")
      assert_equal [ ".claude/skills/dhh/SKILL.md" ], FusionSkills.drifted_files(root)
      assert_empty FusionSkills.locally_edited(root), "a gem moving on is not a local edit"
    end
  end

  test "an app that never installed is not warned that it is behind" do
    within_gems("alpha" => %w[dhh]) do |root|
      assert_silent { FusionSkills.warn_if_installed_skills_are_behind(root) }

      FusionSkills.write_manifest(root, [])
      _, err = capture_io { FusionSkills.warn_if_installed_skills_are_behind(root) }
      assert_match(/1 installed file is behind the bundled gems\. Run: bin\/rails fusion:update/, err)
    end
  end

  test "installed rules are out of date when a gem ships different rules or a different index" do
    within_gems("alpha" => %w[]) do |root|
      rules = File.join(File.dirname(FusionSkills.sources["alpha"][:path]), "alpha_rules")
      FileUtils.mkdir_p(rules)
      File.write(File.join(rules, "INDEX.md"), "- models.md\n")
      File.write(File.join(rules, "models.md"), "Use money.\n")
      FusionSkills.register "alpha", FusionSkills.sources["alpha"][:path], version: "1.0", rules: rules

      assert_empty FusionSkills.out_of_date(root), "an app that never installed is not out of date"

      install_rules(root, "alpha", rules)
      assert_empty FusionSkills.out_of_date(root)

      File.write(File.join(rules, "models.md"), "Use money, and say why.\n")
      assert_equal [ ".claude/rules/alpha/models.md" ], FusionSkills.out_of_date(root)

      File.write(File.join(rules, "views.md"), "Use the auto views.\n")
      File.write(File.join(rules, "INDEX.md"), "- models.md\n- views.md\n")
      assert_equal %w[ .claude/rules/alpha/models.md .claude/rules/alpha/views.md .claude/rules/fusion-rails.md ],
        FusionSkills.out_of_date(root).sort
    end
  end

  private
    # Throwaway gems: each name gets a skills root holding the given skill dirs,
    # registered at version 1.0; the block gets a throwaway app root.
    def within_gems(gems)
      Dir.mktmpdir do |tmp|
        gems.each do |name, skills|
          gem_root = File.join(tmp, "#{name}_skills")
          skills.each do |skill|
            FileUtils.mkdir_p(File.join(gem_root, skill))
            File.write(File.join(gem_root, skill, "SKILL.md"), "# #{skill} (from #{name})\n")
          end
          FusionSkills.register name, gem_root, version: "1.0"
        end
        yield File.join(tmp, "app").tap { |root| FileUtils.mkdir_p(root) }
      end
    end

    # What `fusion_skills:install` writes for a gem's rules, without the generator.
    def install_rules(root, gem_name, folder)
      FusionSkills.rule_files(gem_name).each do |entry|
        FileUtils.mkdir_p(File.join(root, ".claude/rules", gem_name))
        FileUtils.cp(File.join(folder, entry), File.join(root, ".claude/rules", gem_name, entry))
      end
      File.write(File.join(root, FusionSkills::INDEX), FusionSkills.assembled_index)
      FusionSkills.write_manifest(root, [], rules: true)
    end
end
