module Auto
  # What a record is, as data, read from the declarations that already draw its
  # pages: the columns its controller's index table shows, the belongs_to each of
  # those stands for, and the collections the show page tabs. No serializer per
  # model. The JSON templates under app/views/auto and the agent's find tools read
  # the same object, so an API client and a chat answer describe a record alike;
  # what each does with a reference (a link, a display name) is its own.
  class Representation
    attr_reader :record, :controller

    # controller: the class whose declarations shape the record — a nested controller
    # has its own key_attributes. Defaults to the model's registered root controller;
    # a model with none falls back to its columns.
    # viewer: whose reading this is, so a field policy withholds a value here as on
    # the page. The signed-in person by default; the agent, which reads in jobs
    # where Current is unset, names the engager.
    def initialize(record, controller: AutoController.controller_for_model(record.class), viewer: (Current.user if defined?(Current)))
      @record = record.respond_to?(:viewed_by) ? record.viewed_by(viewer) : record
      @controller = controller
    end

    # Column name => value, in table order, foreign keys included: the key a client
    # writes back is the key it read.
    def attributes
      table_attributes.index_with { |attribute| record.public_send(attribute) }
    end

    # Reflection => associated record (or nil), one per belongs_to behind a shown
    # column. Keyed by the reflection so a caller can find the foreign key it stands
    # for as well as its name.
    def references
      table_attributes.filter_map do |attribute|
        reflection = ModelIntrospection.belongs_to_behind(record.class, attribute)
        next unless reflection

        associated = record.public_send(reflection.name)
        # A withheld association reads as absent, as its key does.
        associated = nil if defined?(FusionPolicy::ForbiddenField) && associated.is_a?(FusionPolicy::ForbiddenField)
        [ reflection, associated ]
      end.to_h
    end

    def display_of(other)
      other.public_send(ModelIntrospection.display_method(other.class))
    end

    # The has_many and habtm collections the controller does not hide.
    def collections
      ignored = controller ? controller.ignore_has_many.map(&:to_sym) : []
      ModelIntrospection.collections_on(record.class, ignoring: ignored)
    end

    private

    # A model with no controller has no curation, so every column but the id, which
    # the caller already has.
    def table_attributes
      if controller
        controller.table_attributes.map(&:to_sym)
      else
        record.class.column_names.map(&:to_sym) - %i[ id ]
      end
    end
  end
end
