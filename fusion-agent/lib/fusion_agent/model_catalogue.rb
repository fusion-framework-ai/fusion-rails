# frozen_string_literal: true

module FusionAgent
  # RubyLLM's registry store. RubyLLM reads its registry from its own table when
  # the table has rows, and writes its whole catalogue there the first time it finds
  # the table empty. An empty read makes RubyLLM load the registry from its JSON
  # cache (RubyLLM.config.model_registry_file) or the catalogue bundled with the
  # gem, so the table only ever holds the models engagements use. Writes go to the
  # JSON cache, so `RubyLLM.models.refresh` can add a model newer than the bundled
  # catalogue. `ruby_llm:load_models` writes the table directly; do not run it.
  module ModelCatalogue
    extend self

    def read = []

    def write(registry)
      RubyLLM::Models::Registry::FileStore.new(RubyLLM.config.model_registry_file).write(registry.all)
    end

    def description = "fusion-agent: RubyLLM's catalogue in memory, refreshed into its JSON cache"
  end
end
