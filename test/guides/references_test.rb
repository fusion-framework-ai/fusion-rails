require "test_helper"

class GuideReferencesTest < ActiveSupport::TestCase
  ROOT = File.expand_path("../..", __dir__)
  REFERRERS = [ "README.md", "fusion-agent/README.md", "fusion-mcp/README.md", "guides/README.md", *Dir.glob("skills/**/*.md", base: ROOT) ].freeze
  GUIDE_PATH = %r{(?<![\w/.-])((?:fusion-(?:agent|mcp)/)?guides/[\w/-]+\.md)}

  test "every guide path the README and the skills name is a file" do
    missing = REFERRERS.flat_map do |referrer|
      File.read(File.join(ROOT, referrer)).scan(GUIDE_PATH).flatten.uniq.filter_map do |path|
        "#{referrer} names #{path}" unless guide_exists?(path, referrer)
      end
    end

    assert_empty missing
  end

  test "every link between guides leads to a file" do
    broken = Dir.glob("{guides,guides/source,fusion-agent/guides,fusion-mcp/guides}/*.md", base: ROOT).flat_map do |guide|
      File.read(File.join(ROOT, guide)).scan(/\]\(([^)#\s]+\.md)(?:#[^)]*)?\)/).flatten.uniq.filter_map do |target|
        next if target.match?(%r{\A[a-z]+://})
        "#{guide} links to #{target}" unless File.file?(File.expand_path(target, File.join(ROOT, File.dirname(guide))))
      end
    end

    assert_empty broken
  end

  private
    def guide_exists?(path, referrer)
      [ ROOT, File.join(ROOT, File.dirname(referrer)) ].any? { |base| File.file?(File.join(base, path)) }
    end
end
