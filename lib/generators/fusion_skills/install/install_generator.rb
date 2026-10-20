# frozen_string_literal: true

require "rails/generators"
require "fusion_skills"

module FusionSkills
  # Copies every registered gem's skills into the host's `.claude/skills/`, and its
  # usage rules into `.claude/rules/<gem>/` with the assembled index — the one
  # installer for the whole bundle. Re-running it after `bundle update` is how an
  # app takes new versions, and how a skill or rules a gem no longer ships leave.
  #
  # It refuses when an installed skill differs from what the last install wrote,
  # and names the files. A difference means somebody edited a skill in the app
  # instead of in its gem, and silently overwriting it is how work disappears —
  # while silently leaving it is how one app's copy grows sections no other app
  # ever receives. Neither is acceptable, so it stops and says so.
  #
  # `--force` overwrites, which is right for a fresh app and right once you have
  # moved the edit into the gem where it belongs.
  #
  # Front door: `bin/rails fusion_skills:install`.
  class InstallGenerator < Rails::Generators::Base
    class_option :only, type: :array, default: nil,
      desc: "Install only these skills, by directory name"

    # Thor resolves `directory skill` against these — every registered gem's
    # skills root, searched in registration order (name collisions are refused
    # earlier, by FusionSkills.paths_by_skill).
    def source_paths
      FusionSkills.sources.values.map { |source| source[:path] }
    end

    def refuse_on_local_edits
      return if options[:force]

      edited = FusionSkills.locally_edited(destination_root, skills + retiring)
      edited += FusionSkills.locally_edited_rules(destination_root) if everything?
      return if edited.empty?

      raise Thor::Error, <<~MESSAGE
        #{edited.size} installed #{'file'.pluralize(edited.size)} #{edited.size == 1 ? 'has' : 'have'} been edited since the last install:

        #{edited.map { |path| "  #{path}" }.join("\n")}

        A skill or a rule is edited in its gem, not in the app — a change here is lost
        the next time anybody installs. Move it into the gem and release, or re-run
        with --force to discard it.
      MESSAGE
    end

    # An install predating the manifest left no record of what it wrote, so an
    # edited file and a gem that has moved ahead are indistinguishable. Rather
    # than guess, say so once and let --force establish the baseline.
    def refuse_without_a_manifest
      return if options[:force] || FusionSkills.installed_manifest(destination_root)

      drifted = FusionSkills.drifted_files(destination_root, skills)
      return if drifted.empty?

      raise Thor::Error, <<~MESSAGE
        #{drifted.size} installed #{'file'.pluralize(drifted.size)} #{drifted.size == 1 ? 'differs' : 'differ'} from the bundled gems, and there is no record of what the last install wrote:

        #{drifted.map { |path| "  #{path}" }.join("\n")}

        Check whether any of these were edited here. Then re-run with --force, which
        installs and writes that record, so later upgrades can tell an edit from a gem
        that has simply moved on.
      MESSAGE
    end

    def copy_skills
      skills.each do |skill|
        directory skill, ".claude/skills/#{skill}", force: true
      end
    end

    # Rules, the index and retirement are all-or-nothing: `--only` installs some
    # skills and leaves everything else as it was.
    def copy_rules
      return unless everything?

      FusionSkills.rule_gems.each do |gem_name|
        folder = FusionSkills.rules_sources[gem_name][:rules]
        FusionSkills.rule_files(gem_name).each do |entry|
          create_file File.join(FusionSkills::RULES_DIRECTORY, gem_name, entry), File.read(File.join(folder, entry)), force: true
        end
      end
    end

    def write_index
      return unless everything?

      if (index = FusionSkills.assembled_index)
        create_file FusionSkills::INDEX, index, force: true
      elsif File.exist?(File.join(destination_root, FusionSkills::INDEX))
        remove_file FusionSkills::INDEX
      end
    end

    def remove_what_no_gem_ships
      return unless everything?

      retiring.each { |skill| remove_dir File.join(FusionSkills::SKILLS_DIRECTORY, skill) }
      FusionSkills.retired_rule_gems(destination_root).each { |gem_name| remove_dir File.join(FusionSkills::RULES_DIRECTORY, gem_name) }
    end

    def record_what_was_installed
      FusionSkills.write_manifest(destination_root, skills, rules: everything?)
    end

    def report
      say_status :installed,
        "#{skills.size} #{'skill'.pluralize(skills.size)} from #{FusionSkills.sources.keys.join(', ')} into .claude/skills/", :green
      return unless everything? && FusionSkills.rule_gems.any?

      say_status :installed, "usage rules from #{FusionSkills.rule_gems.join(', ')} into .claude/rules/", :green
    end

    private
      def everything? = options[:only].blank?

      def retiring
        @retiring ||= everything? ? FusionSkills.retired_skills(destination_root) : []
      end

      def skills
        requested = options[:only]
        return FusionSkills.skill_names if requested.blank?

        unknown = requested - FusionSkills.skill_names
        raise Thor::Error, "Unknown skills: #{unknown.join(', ')}" if unknown.any?

        requested
      end
  end
end
