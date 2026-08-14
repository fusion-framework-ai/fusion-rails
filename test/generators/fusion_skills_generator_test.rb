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
end
