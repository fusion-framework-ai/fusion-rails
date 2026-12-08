module Auto
  class ModelIntrospection
    attr_reader :model

    # Thread-safe, class-level cache of introspection instances per model.
    # Model metadata (columns, associations) is static, so one instance per model is sufficient.
    def self.for(model)
      @cache ||= Concurrent::Map.new
      @cache.compute_if_absent(model) { new(model) }
    end

    def initialize(model)
      @model = model
    end

    # A belongs_to named by its association, such as :client, shows as its foreign key
    # does: the record's name, linked to its page.
    def visible_columns(attribute_names)
      attribute_names.map { |a| foreign_key_of(a) || a }.uniq
                     .reject { |a| polymorphic_type_columns.include?(a) || inheritance_column?(a) }
    end

    # A polymorphic pair is one field, drawn for its key, that writes both columns,
    # so it is a field only while the form may write both.
    def form_attributes(permitted_attributes)
      permitted_attributes.filter_map do |attribute_name|
        next if polymorphic_type_columns.include?(attribute_name)

        if (polymorphic = polymorphic_associations[attribute_name])
          [attribute_name, polymorphic] if permitted_attributes.include?(polymorphic.foreign_type.to_sym)
        else
          [attribute_name, belongs_to_associations[attribute_name]]
        end
      end
    end

    # The classes a new record can be born as — the descendants, never the base. A
    # base with subclasses is abstract in spirit: its own name in the list would let
    # a form mint the very rows the subclasses exist to replace. Descendants are
    # complete because the railtie eager-loads app/models on every to_prepare.
    def type_choices
      @type_choices ||= model.descendants.sort_by(&:name).map { |sub| [ sub.model_name.human, sub.sti_name ] }
    end

    def column_header(attribute_name)
      if (association = belongs_to_for(attribute_name))
        association.klass.model_name.human
      elsif (polymorphic = polymorphic_for(attribute_name))
        polymorphic.name.to_s.humanize
      else
        model.human_attribute_name(attribute_name)
      end
    end

    # The name of the collection on a parent that holds records of the child model,
    # which is what a nested controller renders and searches. Every collection macro
    # counts, not has_many alone: a cohort holding its students through
    # has_and_belongs_to_many is the same nesting as a faculty holding its people,
    # and the parent has no foreign key to find either way.
    def self.collection_name_on(parent_class, holding:)
      parent_class.reflect_on_all_associations
        .find { |a| a.collection? && a.klass == holding }&.name
    end

    # The association a parent declares to the child model, of either number: a
    # parent holding one nests exactly as a parent holding many does, and the
    # difference shows only in how the child is reached. belongs_to is excluded
    # because a parent pointing at its child is the relationship upside down, and
    # a polymorphic one cannot answer for its class at all.
    def self.nested_reflection_on(parent_class, holding:)
      parent_class.reflect_on_all_associations
        .find { |a| %i[has_many has_one].include?(a.macro) && a.klass == holding }
    end

    # Every collection a model holds, minus the ones its controller hides. Same
    # reading as above: the macro that declared it does not decide whether it is one.
    def self.collections_on(model, ignoring: [])
      model.reflect_on_all_associations
        .select(&:collection?)
        .reject { |a| ignoring.include?(a.name) || created_only_under?(model, a) }
    end

    # A child whose nested controller only creates it, such as an approval, shows through
    # its parent's own attributes, so it is no collection of the parent's: it has no tab
    # and no list's URL. No GET answers the address its create route shares with a list.
    def self.created_only_under?(model, association)
      route = AutoController.nested_routes[model.model_name.route_key.to_sym].find { it[:owner] == association.klass.name }
      route.present? && route[:only].present? && route[:only].map(&:to_sym).exclude?(:index)
    end

    # The association a foreign key column stands for, or nil when the column is just
    # a column. A polymorphic key cannot answer for its class and is not one.
    def self.belongs_to_behind(model, attribute)
      model.reflect_on_all_associations(:belongs_to).find do |reflection|
        !reflection.polymorphic? && reflection.foreign_key.to_s == attribute.to_s
      end
    end

    # The same, with a polymorphic key counted: the record behind it is read from
    # the row, so a reader that has the row can name it.
    def self.association_behind(model, attribute)
      model.reflect_on_all_associations(:belongs_to).find { |reflection| reflection.foreign_key.to_s == attribute.to_s }
    end

    # The belongs_to on a child that its parent's has_many or has_one points back
    # at: the one the URL of a nested controller decides. Found through the parent's
    # key rather than the child's class, because a child with two associations to
    # the parent's class has only one that the parent holds it by. A has_many
    # :through has no key on the child, so there is nothing to find.
    def self.parent_association_on(child, parent_class)
      reflection = nested_reflection_on(parent_class, holding: child)
      return if reflection.nil? || reflection.through_reflection?

      if reflection.options[:as]
        child.reflect_on_association(reflection.options[:as])
      else
        child.reflect_on_all_associations(:belongs_to).find do |candidate|
          !candidate.polymorphic? && candidate.foreign_key.to_s == reflection.foreign_key.to_s
        end
      end
    end

    # The associations typeahead_belongs_to: names, as symbols. A name that is not a
    # belongs_to, or is the parent a nested controller's URL decides, raises while
    # the declaration loads rather than when a request reaches the form.
    def self.typeahead_associations(model, names, parent_model: nil)
      parent_association = parent_association_on(model, parent_model) if parent_model

      Array(names).map(&:to_sym).each do |association_name|
        reflection = model.reflect_on_association(association_name)
        unless reflection&.belongs_to?
          raise ArgumentError, "#{model.name}: typeahead_belongs_to: names #{association_name.inspect}, and #{model.name} has no belongs_to of that name"
        end
        if parent_association && reflection.name == parent_association.name
          raise ArgumentError, "#{model.name}: typeahead_belongs_to: names #{association_name.inspect}, which is the parent its nested controller " \
            "is reached through. The URL decides the parent, so the form has no field for it."
        end
      end
    end

    # The models a polymorphic belongs_to can point at: those declaring an
    # association `as:` its name, which is what `include Commentable` sets up. A
    # subclass inherits its base's declaration and is searched as part of the base,
    # so only the class that declares it is listed.
    def self.polymorphic_targets(association_name)
      name = association_name.to_s
      declaring = ActiveRecord::Base.descendants.reject(&:abstract_class?).select do |klass|
        klass.reflect_on_all_associations.any? { |association| association.options[:as].to_s == name }
      end
      declaring.reject { |klass| declaring.any? { |other| klass < other } }
    end

    # The column a list of records is offered in order of: the name people know
    # them by when it is a column, else the id. A name that is a method cannot be
    # ordered by in SQL.
    def self.display_order(klass)
      method = display_method(klass)
      klass.column_names.include?(method.to_s) ? method : :id
    end

    # A user is named by an email address until it has a name.
    # The columns Rails keeps out of its logs and `inspect` (filter_attributes): a
    # password digest, a token, a key. Email is the exception, as in the change log.
    # The auto views neither show, accept nor search them unless `permit:` names them.
    def secret_columns
      @secret_columns ||= begin
        filter = ActiveSupport::ParameterFilter.new(model.filter_attributes - [ :email, "email" ])
        model.column_names.reject { |name| filter.filter_param(name, true) == true }.map(&:to_sym)
      end
    end

    def self.display_method(klass)
      %i[name title label email_address].detect { |m| klass.method_defined?(m) || klass.column_names.include?(m.to_s) } || :id
    end

    def child_columns(association, parent_model, attribute_names: nil)
      attribute_names ||= aggregated(association.klass, association.klass.column_names.map(&:to_sym) - [:id, :created_at, :updated_at])

      back_ref_cols = association.klass.reflect_on_all_associations(:belongs_to).select { |bt|
        if bt.polymorphic?
          association.options[:as] && bt.name == association.options[:as]
        else
          bt.klass == parent_model
        end
      }.flat_map { |bt| bt.polymorphic? ? [bt.foreign_key.to_sym, :"#{bt.name}_type"] : [bt.foreign_key.to_sym] }.to_set

      attribute_names.reject { |a| back_ref_cols.include?(a) }
    end

    def belongs_to_for(attribute_name)
      belongs_to_associations[attribute_name]
    end

    def polymorphic_for(attribute_name)
      polymorphic_associations[attribute_name]
    end

    # The has_one_attached reflection an attribute names, or nil. An attachment is not a
    # column, so it never reaches a form on its own — a model has to name it in `permit:`.
    # Once named it is a field like any other: a file input to write it, a download link
    # to read it. has_many_attached is a collection rather than a field, and stays out.
    def attachment_for(attribute_name)
      return unless model.respond_to?(:attachment_reflections)

      reflection = model.attachment_reflections[attribute_name.to_s]
      reflection if reflection&.macro == :has_one_attached
    end

    private

    def belongs_to_associations
      @belongs_to_associations ||= model.reflect_on_all_associations(:belongs_to)
                                        .reject(&:polymorphic?)
                                        .index_by { |a| a.foreign_key.to_sym }
    end

    def polymorphic_associations
      @polymorphic_associations ||= model.reflect_on_all_associations(:belongs_to)
                                         .select(&:polymorphic?)
                                         .index_by { |a| a.foreign_key.to_sym }
    end

    def inheritance_column?(attribute_name)
      attribute_name.to_s == model.inheritance_column
    end

    def polymorphic_type_columns
      @polymorphic_type_columns ||= polymorphic_associations.values
                                                             .map { |a| :"#{a.name}_type" }
                                                             .to_set
    end

    def polymorphic_columns
      @polymorphic_columns ||= polymorphic_associations.values
                                                        .flat_map { |a| [:"#{a.name}_type", a.foreign_key.to_sym] }
                                                        .to_set
    end

    def foreign_key_of(attribute_name)
      return unless model.respond_to?(:reflect_on_association)

      association = model.reflect_on_association(attribute_name)
      association.foreign_key.to_sym if association&.belongs_to? && !association.polymorphic?
    end

    # A money attribute is two columns; it is shown as one, in the place of the first.
    def aggregated(klass, columns)
      klass.reflect_on_all_aggregations.reduce(columns) do |names, aggregation|
        mapped = aggregation.mapping.map { |column, _| column.to_sym }
        first = names.index { |name| mapped.include?(name) }
        next names unless first

        names.reject { |name| mapped.include?(name) }.insert(first, aggregation.name)
      end
    end
  end
end
