# frozen_string_literal: true

module FusionRails
  # The records a companion service may read, and the columns it may read of each. An
  # application declares its own in app/datasets, one class for each, once
  # `rails generate fusion_dataset` has run.
  class Dataset
    # A reload in development forgets the classes it replaced, a refused one among them.
    extend ActiveSupport::DescendantsTracker

    autoload :OneAtATime, "fusion_rails/dataset/one_at_a_time"

    BATCH_SIZE = 1000
    QUERY_TIME_LIMIT = "30s"

    # What a line can hold without giving away more than its column. A record or a hash
    # would bring every attribute it has.
    PLAIN_VALUES = [ NilClass, TrueClass, FalseClass, Numeric, String, Symbol, Date, Time, ActiveSupport::TimeWithZone, Money,
      FusionPolicy::ForbiddenField ].freeze

    class << self
      attr_reader :model, :scope, :column_names

      # The scope is a lambda, as an Active Record scope's is, so a check at the start needs
      # no database.
      def records(model, scope = -> { self })
        @model, @scope = model, scope
      end

      def columns(*names)
        @column_names = names.map(&:to_sym)
      end

      def dataset_name = name.delete_suffix("Dataset").underscore

      def find_by_name(name) = descendants.find { it.model && it.dataset_name == name }

      # Raises when a declaration would give away what the application keeps in. A class that
      # declares nothing, as ApplicationDataset does, is no dataset.
      def verify!
        return if model.nil? && column_names.nil?

        refuse "declares no records or no columns" if model.nil? || column_names.blank?
        refuse "reads #{model.name}, which has no policy to say who may see its records" unless AutoController::Authorizable.policy_defined?(model)

        { "which is an association: name its key or a method that returns one value" => column_names.select { model.reflect_on_association(it) },
          "which is marked as sensitive" => column_names.select { names_of(it).intersect?(sensitive) },
          "which is encrypted" => column_names.select { names_of(it).intersect?(encrypted) },
          "which filter_parameters keeps out of the logs" => column_names.select { names_of(it).any? { |name| filtered?(name) } } }.each do |reason, names|
          refuse "has the column #{names.first}, #{reason}" if names.any?
        end
      end

      private
        def refuse(reason) = raise(ArgumentError, "#{name} #{reason}")

        # A subclass of the model can keep in more than the model does.
        def models = [ model, *model.descendants ]

        # An alias gives away the column it stands for.
        def names_of(column) = [ column, *models.filter_map { it.attribute_aliases[column.to_s]&.to_sym } ]

        def sensitive = models.flat_map(&:sensitive_attributes)

        def encrypted = models.flat_map { it.encrypted_attributes.to_a }.map(&:to_sym)

        def filtered?(column)
          models.any? { |model| ActiveSupport::ParameterFilter.new(model.filter_attributes).filter_param(column.to_s, true) != true }
        end
    end

    def initialize(user)
      @user = user
    end

    def readable? = model.viewable_by?(@user)

    # Yields rows, a batch at a time, each a hash of its columns.
    def each_batch
      on_the_reader do
        records.find_in_batches(batch_size: BATCH_SIZE) { |batch| yield batch.map { row(it) } }
      end
    end

    private
      delegate :model, :scope, :column_names, to: :class

      def records
        AutoController::Authorizable.visible(model.all.instance_exec(&scope), model, @user).includes(parents)
      end

      # A key is withheld when the user may not see the record it names, so each is read.
      def parents = column_names.filter_map { Auto::ModelIntrospection.association_behind(model, it)&.name }

      def row(record)
        Auto::Representation.new(record, attributes: column_names, viewer: @user).attributes.each do |column, value|
          next if PLAIN_VALUES.any? { it === value }

          raise TypeError, "#{self.class.name} has the column #{column}, which holds a #{value.class.name} and not one plain value"
        end
      end

      # The application's read replica when it has one, so a long read is not the writer's.
      def on_the_reader(&)
        ActiveRecord::Base.connected_to(role: replica? ? ActiveRecord.reading_role : ActiveRecord.writing_role) { with_time_limit(&) }
      end

      def replica?
        model.connection_handler.retrieve_connection_pool(model.connection_specification_name, role: ActiveRecord.reading_role).present?
      end

      # SET LOCAL ends with the transaction, so the connection goes back as it was.
      def with_time_limit
        model.transaction do
          connection = model.lease_connection
          connection.execute("SET LOCAL statement_timeout = '#{QUERY_TIME_LIMIT}'") if connection.adapter_name == "PostgreSQL"
          yield
        end
      end
  end
end
