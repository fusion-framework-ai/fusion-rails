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
    # attributes: the attributes to read, in place of the ones the controller shows.
    # viewer: whose reading this is, so a field policy withholds a value here as on
    # the page. The signed-in person by default; the agent, which reads in jobs
    # where Current is unset, names the engager.
    def initialize(record, controller: AutoController.controller_for_model(record.class), attributes: nil, viewer: (Current.user if defined?(Current)))
      @record = record.respond_to?(:viewed_by) ? record.viewed_by(viewer) : record
      @controller = controller
      @table_attributes = attributes
      @viewer = viewer
    end

    # Column name => value, in table order, foreign keys included: the key a client
    # writes back is the key it read. The key of a parent the viewer may not see
    # reads as a withheld field does, so the record's class is all it gives away.
    def attributes
      table_attributes.index_with do |attribute|
        withheld_parent_keys.include?(attribute) ? FusionPolicy::ForbiddenField.new : plain(record.public_send(attribute))
      end
    end

    # Reflection => associated record (or nil), one per belongs_to behind a shown
    # column, a polymorphic one included. Keyed by the reflection so a caller can
    # find the foreign key it stands for as well as its name.
    def references
      table_attributes.filter_map do |attribute|
        reflection = ModelIntrospection.association_behind(record.class, attribute)
        next unless reflection

        associated = record.public_send(reflection.name)
        # A withheld association reads as absent, as its key does, and so does a
        # record the viewer's policy hides from them.
        associated = nil if defined?(FusionPolicy::ForbiddenField) && associated.is_a?(FusionPolicy::ForbiddenField)
        associated = nil if associated && !AutoController::Authorizable.viewable?(associated, @viewer)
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

    # A rich text attribute reads as the HTML it stores, which is what a client
    # writes back, and not as Action Text's own record.
    def plain(value)
      defined?(ActionText::RichText) && value.is_a?(ActionText::RichText) ? value.body&.to_html.to_s : value
    end

    # The columns of each shown parent the viewer's policy hides from them: its
    # key, and its type for a polymorphic one.
    def withheld_parent_keys
      @withheld_parent_keys ||= table_attributes.flat_map do |attribute|
        reflection = ModelIntrospection.association_behind(record.class, attribute)
        next [] unless reflection

        associated = record.public_send(reflection.name)
        next [] if associated.nil? || (defined?(FusionPolicy::ForbiddenField) && associated.is_a?(FusionPolicy::ForbiddenField))
        next [] if AutoController::Authorizable.viewable?(associated, @viewer)

        [ reflection.foreign_key.to_sym, (reflection.foreign_type.to_sym if reflection.polymorphic?) ].compact
      end
    end

    # A model with no controller has no curation, so every column but the id, which
    # the caller already has.
    def table_attributes
      @table_attributes ||= controller ? controller.table_attributes.map(&:to_sym) : record.class.column_names.map(&:to_sym) - %i[ id ]
    end
  end
end
