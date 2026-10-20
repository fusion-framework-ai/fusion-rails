# frozen_string_literal: true

require 'test_helper'
require 'rails/generators'
require 'generators/fusion_skills/install/install_generator'

class FusionSkillsGeneratorTest < Rails::Generators::TestCase
  tests FusionSkills::InstallGenerator
  destination File.expand_path('../tmp', __dir__)

  setup do
    prepare_destination
    @real_sources = FusionSkills.sources.dup
    FusionSkills.sources.clear

    @gem_root = File.join(destination_root, 'gem_skills')
    FileUtils.mkdir_p(File.join(@gem_root, 'dhh'))
    File.write(File.join(@gem_root, 'dhh', 'SKILL.md'), "# dhh\n")
    FusionSkills.register 'test-gem', @gem_root, version: '9.9'
  end

  teardown do
    FusionSkills.sources.clear
    FusionSkills.sources.merge!(@real_sources)
  end

  test 'installs every registered skill and records one manifest' do
    run_generator

    assert_file '.claude/skills/dhh/SKILL.md', /# dhh/
    assert_file '.claude/.fusion-skills-manifest.json' do |content|
      manifest = JSON.parse(content)
      assert_equal({ 'test-gem' => '9.9' }, manifest['sources'])
      assert manifest['files'].key?('dhh')
    end
  end

  test 'refuses when an installed skill was edited in the app, and --force overwrites' do
    run_generator
    File.write(File.join(destination_root, '.claude/skills/dhh/SKILL.md'), 'edited here')

    # Thor turns the refusal into a printed error and aborts the run — assert on
    # what that means: the message names the file, and the edit survives.
    output = capture(:stderr) { run_generator }
    assert_match(/edited since the last install/, output)
    assert_file '.claude/skills/dhh/SKILL.md', /edited here/

    run_generator [ '--force' ]
    assert_file '.claude/skills/dhh/SKILL.md', /# dhh/
  end

  test 'the first unified install migrates and retires a per-set manifest' do
    # An app that installed under the old per-set world: the skill on disk, its
    # record in a legacy manifest, no unified manifest.
    FileUtils.mkdir_p(File.join(destination_root, '.claude/skills/dhh'))
    File.write(File.join(destination_root, '.claude/skills/dhh/SKILL.md'), "# dhh\n")
    legacy = File.join(destination_root, '.claude/.fusion-rails-skills-manifest.json')
    File.write(legacy, JSON.generate(
      'version' => '0.5.0',
      'files' => { 'dhh' => { 'SKILL.md' => Digest::SHA256.hexdigest("# dhh\n") } }))

    run_generator

    assert_not File.exist?(legacy), 'the per-set manifest is retired'
    assert_file '.claude/.fusion-skills-manifest.json' do |content|
      assert JSON.parse(content)['files'].key?('dhh')
    end
  end

  test 'a legacy-recorded local edit still refuses before the unified manifest exists' do
    FileUtils.mkdir_p(File.join(destination_root, '.claude/skills/dhh'))
    File.write(File.join(destination_root, '.claude/skills/dhh/SKILL.md'), 'edited here')
    File.write(File.join(destination_root, '.claude/.fusion-rails-skills-manifest.json'),
      JSON.generate('files' => { 'dhh' => { 'SKILL.md' => Digest::SHA256.hexdigest("# dhh\n") } }))

    output = capture(:stderr) { run_generator }
    assert_match(/edited since the last install/, output)
    assert_file '.claude/skills/dhh/SKILL.md', /edited here/
  end

  test 'installs each gem\'s rules into its own folder, and the index after the precedence' do
    register_rules 'test-gem', 'PRECEDENCE.md' => "# Precedence\n\n1. What was asked.\n",
      'INDEX.md' => "- Models: `.claude/rules/test-gem/models.md`\n",
      'models.md' => "---\npaths: app/models/**\n---\n\n# Models\n"
    register_rules 'werks', 'INDEX.md' => "- Design: `.claude/rules/werks/design.md`\n", 'design.md' => "# Design\n",
      layer: :delivery

    run_generator

    assert_file '.claude/rules/test-gem/models.md', /paths: app\/models/
    assert_file '.claude/rules/werks/design.md'
    assert_no_file '.claude/rules/test-gem/INDEX.md'
    assert_no_file '.claude/rules/test-gem/PRECEDENCE.md'
    assert_file '.claude/rules/fusion-rails.md' do |index|
      assert_match(/\A<!-- Written by bin\/rails fusion_skills:install/, index)
      order = [ '# Precedence', '## test-gem', 'test-gem/models.md', '## werks: adds to the rules above, never overrides them' ]
      assert_equal order, order.sort_by { |text| index.index(text) }
    end
  end

  test 'removes the skills and rules it installed that no gem ships any more, and nothing else' do
    register_rules 'retiring-gem', 'INDEX.md' => "- Old\n", 'old.md' => "# Old\n"
    FileUtils.mkdir_p(File.join(@gem_root, 'old-skill'))
    File.write(File.join(@gem_root, 'old-skill', 'SKILL.md'), "# old\n")
    run_generator
    own = File.join(destination_root, '.claude/skills/my-own/SKILL.md')
    FileUtils.mkdir_p(File.dirname(own))
    File.write(own, "# mine\n")

    FileUtils.rm_rf(File.join(@gem_root, 'old-skill'))
    FusionSkills.sources.delete('retiring-gem')
    run_generator

    assert_no_file '.claude/skills/old-skill'
    assert_no_file '.claude/rules/retiring-gem'
    assert_no_file '.claude/rules/fusion-rails.md'
    assert_file '.claude/skills/dhh/SKILL.md'
    assert_file '.claude/skills/my-own/SKILL.md', /mine/
  end

  test 'refuses when an installed rule was edited in the app, and --force overwrites' do
    register_rules 'test-gem', 'INDEX.md' => "- Models\n", 'models.md' => "# Models\n"
    run_generator
    File.write(File.join(destination_root, '.claude/rules/test-gem/models.md'), 'edited here')

    output = capture(:stderr) { run_generator }
    assert_match(/edited since the last install/, output)
    assert_file '.claude/rules/test-gem/models.md', /edited here/

    run_generator [ '--force' ]
    assert_file '.claude/rules/test-gem/models.md', /# Models/
  end

  test '--only installs skills and leaves rules and retirement alone' do
    register_rules 'test-gem', 'INDEX.md' => "- Models\n", 'models.md' => "# Models\n"

    run_generator [ '--only', 'dhh' ]

    assert_file '.claude/skills/dhh/SKILL.md'
    assert_no_file '.claude/rules/test-gem/models.md'
    assert_no_file '.claude/rules/fusion-rails.md'
  end

  private

  def register_rules(gem_name, layer: :fusion, **files)
    folder = File.join(destination_root, "#{gem_name}_rules")
    files.each do |name, content|
      FileUtils.mkdir_p(File.dirname(File.join(folder, name)))
      File.write(File.join(folder, name), content)
    end
    skills = gem_name == 'test-gem' ? @gem_root : File.join(destination_root, "#{gem_name}_skills")
    FusionSkills.register gem_name, skills, version: '1.0', rules: folder, layer: layer
  end
end
