require "test_helper"
require "prism"

# The usage rules Claude Code loads in an application, checked against this
# repository, so a rule cannot go on naming what no longer exists. It checks what a
# machine can: the files the index names, every guide section a rule cites, every
# `bin/rails` task, every name a Fusion rule's prose mentions, a source for every
# Rails rule, and that every Ruby
# example parses. It cannot check that a sentence is true; each topic is read
# against its guide when it is written.
class UsageRulesTest < ActiveSupport::TestCase
  ROOT = File.expand_path("../..", __dir__)
  # Each gem's rules folder, by the name the installer copies it under.
  RULE_SETS = { "fusion-rails" => File.join(ROOT, "rules"), "fusion-agent" => File.join(ROOT, "fusion-agent/rules"),
    "fusion-mcp" => File.join(ROOT, "fusion-mcp/rules") }.freeze
  GUIDES = [ File.join(ROOT, "guides/source"), File.join(ROOT, "fusion-agent/guides"), File.join(ROOT, "fusion-mcp/guides") ].freeze
  SPECIAL = %w[ INDEX.md PRECEDENCE.md ].freeze

  # Where a Fusion name a rule mentions must still appear.
  CODE = %w[ lib app fusion-agent/lib fusion-agent/app fusion-mcp/lib fusion-mcp/app ].flat_map do |dir|
    Dir.glob(File.join(ROOT, dir, "**/*.{rb,erb,rake}"))
  end.map { |path| File.read(path) }.join("\n").freeze

  test "every topic declares the files it loads for" do
    topics.each do |topic|
      front_matter = File.read(topic)[/\A---\n(.*?)\n---\n/m, 1]
      assert front_matter&.match?(/^paths: \S/), "#{relative(topic)} has no paths: front matter"
    end
  end

  test "each gem's index names every topic, and every topic it names exists" do
    RULE_SETS.each do |gem_name, folder|
      named = File.read(File.join(folder, "INDEX.md")).scan(%r{\.claude/rules/#{gem_name}/([\w-]+\.md)}).flatten
      in_folder = topics.select { |topic| File.dirname(topic) == folder }.map { |topic| File.basename(topic) }
      assert_equal in_folder.sort, named.sort, "#{gem_name}'s INDEX.md"
    end
  end

  test "every guide section a rule cites exists" do
    missing = rule_files.flat_map do |file|
      citations(File.read(file)).reject { |guide, section| section_exists?(guide, section) }
        .map { |guide, section| "#{relative(file)}: #{guide} › #{section}" }
    end
    assert_empty missing, "Cited guide sections that do not exist:\n#{missing.join("\n")}"
  end

  test "every bin/rails task a rule names exists" do
    tasks = Dir.glob(File.join(ROOT, "{lib,fusion-agent/lib,fusion-mcp/lib}/tasks/*.rake")).flat_map { |path| rake_tasks(File.read(path)) }
    named = rule_files.flat_map { |file| File.read(file).scan(/bin\/rails ([a-z_]+:[a-z_]+)/).flatten }.uniq
    assert_empty named - tasks
  end

  test "every name in a Fusion rule's prose still exists in the code" do
    missing = rule_files.flat_map do |file|
      prose_names(fusion_part(File.read(file))).reject { |name| CODE.match?(/(?<![\w:])#{Regexp.escape(name)}(?![\w])/) }
        .map { |name| "#{relative(file)}: #{name}" }
    end
    assert_empty missing, "Names no longer found in lib/ or app/:\n#{missing.join("\n")}"
  end

  test "every Rails rule cites a public source" do
    unsourced = rule_files.flat_map do |file|
      rails_part(File.read(file)).split(/^## /).drop(1).reject { |rule| rule.match?(%r{\]\(https://}) }
        .map { |rule| "#{relative(file)}: #{rule.lines.first.strip}" }
    end
    assert_empty unsourced, "Rails rules without a source:\n#{unsourced.join("\n")}"
  end

  test "every Ruby example parses" do
    rule_files.each do |file|
      File.read(file).scan(/^```ruby\n(.*?)^```/m).flatten.each do |code|
        errors = Prism.parse(code).errors
        assert_empty errors, "#{relative(file)}: #{errors.map(&:message).join(', ')}\n#{code}"
      end
    end
  end

  private
    def rule_files = RULE_SETS.values.flat_map { |folder| Dir.glob(File.join(folder, "*.md")) }.sort

    # A topic holds Fusion's rules, then Rails', under a heading that says so.
    RAILS_HEADING = /^# .*Rails rules$/
    def fusion_part(text) = text.split(RAILS_HEADING).first
    def rails_part(text) = text.split(RAILS_HEADING)[1].to_s
    def topics = rule_files.reject { |file| SPECIAL.include?(File.basename(file)) }
    def relative(path) = path.delete_prefix("#{ROOT}/")

    # `guide.md › Section`, and the `› Section` that follow it, which cite the same guide.
    def citations(text)
      text.scan(/\(([^()]*›[^()]*)\)/).flatten.flat_map do |group|
        guide = nil
        group.scan(/`([^`]*)`/).flatten.filter_map do |token|
          if (match = token.match(/\A([\w-]+\.md) › (.+)\z/))
            guide = match[1]
            [ guide, match[2] ]
          elsif (match = token.match(/\A› (.+)\z/))
            [ guide, match[1] ]
          end
        end
      end
    end

    def section_exists?(guide, section)
      path = GUIDES.map { |dir| File.join(dir, guide) }.find { |candidate| File.exist?(candidate) }
      path && File.read(path).match?(/^\#{2,4} #{Regexp.escape(section)}$/)
    end

    def rake_tasks(source)
      namespace = source[/namespace :(\w+)/, 1]
      source.scan(/^\s*task (\w+):/).flatten.map { |task| "#{namespace}:#{task}" }
    end

    # Words a rule names that are Ruby's, Rails' or an example's, not Fusion's.
    NOT_FUSION = %w[ CLAUDE update_all api_key approvable_by? role_ issued_at ].freeze

    # Every name in backticks in the prose, outside code blocks and citations:
    # snake_case methods and columns, and constants.
    def prose_names(text)
      prose = text.gsub(/^```.*?^```/m, "").sub(/\A---\n.*?\n---\n/m, "")
      tokens = prose.scan(/`([^`]+)`/).flatten.reject { |token| token.include?("›") || token.end_with?(".md") }
      names = tokens.flat_map { |token| token.scan(/\b(?:[a-z][a-z0-9]*_[a-z0-9_]*[?!]?|[A-Z]\w*(?:::\w+)*)/) }
      names.uniq - NOT_FUSION
    end
end
