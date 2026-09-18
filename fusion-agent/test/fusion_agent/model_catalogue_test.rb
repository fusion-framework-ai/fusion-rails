require "test_helper"

# The registry is RubyLLM's catalogue in memory; the table is only the models in
# use. Refreshing goes where RubyLLM puts it without a database: its JSON cache.
class FusionAgent::ModelCatalogueTest < ActiveSupport::TestCase
  test "is RubyLLM's registry store, and reads as empty so the catalogue loads from RubyLLM's own files" do
    assert_equal FusionAgent::ModelCatalogue, RubyLLM.config.model_registry_store
    assert_empty FusionAgent::ModelCatalogue.read
    assert_operator RubyLLM.models.all.size, :>, 100
  end

  test "a refresh writes RubyLLM's JSON cache, never the table" do
    was = RubyLLM.config.model_registry_file
    Dir.mktmpdir do |dir|
      RubyLLM.config.model_registry_file = File.join(dir, "models.json")

      assert_no_difference -> { RubyLLM::ActiveRecord::Model.count } do
        FusionAgent::ModelCatalogue.write(RubyLLM::Models.new(RubyLLM.models.all.first(3)))
      end
      assert_equal 3, JSON.parse(File.read(RubyLLM.config.model_registry_file)).size
    end
  ensure
    RubyLLM.config.model_registry_file = was
  end
end
