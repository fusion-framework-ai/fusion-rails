require "test_helper"
require_relative "../../guides/fusion_guides"

module GuidesTestHelper
  GUIDE = <<~MARKDOWN
    # Money

    This guide covers money.

    After reading this guide, you will know:

    * How to declare an amount.

    --------------------------------------------------------------------------------

    ## Declaring an Amount

    Read the [comments guide](comments.md#the-model) first.

    ### The Column

    NOTE: The column holds cents.

    ```ruby
    money :price
    ```
  MARKDOWN

  COMMENTS = <<~MARKDOWN
    # Comments

    ## The Model

    Text.
  MARKDOWN

  # A source directory with two guides: money in the guide format, comments not yet ported.
  def within_guides(files = {})
    Dir.mktmpdir do |root|
      source = File.join(root, "guides/source")
      FileUtils.mkdir_p(source)
      { "money.md" => GUIDE, "comments.md" => COMMENTS, "documents.yaml" => manifest }.merge(files).each do |name, text|
        File.write(File.join(source, name), text) if text
      end
      yield source, root
    end
  end

  def manifest(extra = "")
    <<~YAML
      - name: Models
        documents:
          - name: Money
            url: money.html
            description: How `money :price` stores an amount.
            summary: An amount and its currency in one attribute.
          - name: Comments
            url: comments.html
            work_in_progress: true
            description: How a model takes comments.
      #{extra}
    YAML
  end

  def render(source, name, root: File.dirname(File.dirname(source)))
    catalogue = FusionGuides::Catalogue.new(source)
    path = File.join(source, name)
    links = FusionGuides::Links.new(catalogue: catalogue, source: path, root: root, assets: File.join(root, "guides/assets"), repository_url: "https://example.test/repo")
    FusionGuides::Markdown.new(links: links).render(FusionGuides::Guide.new(path))
  end
end
