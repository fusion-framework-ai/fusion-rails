module Auto
  module Mcp
    class Action
      ALL = {
        index:   { verb: "GET",    arguments: %i[ query page ],    description: "Find the records of a resource, a page at a time." },
        show:    { verb: "GET",    arguments: %i[ id ],            description: "Show one record of a resource, with all its attributes." },
        create:  { verb: "POST",   arguments: %i[ attributes ],    description: "Create a record of a resource." },
        update:  { verb: "PATCH",  arguments: %i[ id attributes ], description: "Change a record of a resource." },
        destroy: { verb: "DELETE", arguments: %i[ id ],            description: "Delete a record of a resource." }
      }.freeze

      ARGUMENT_SCHEMAS = {
        id:         { type: "string",  description: "The record's id, from index." },
        attributes: { type: "object",  description: "The attributes to set, named as show returns them." },
        query:      { type: "string",  description: "Text to match, such as all or part of a name." },
        page:       { type: "integer", description: "The page of results, from 1." }
      }.freeze

      attr_reader :name

      def self.offered = ALL.keys.map { |name| new(name) }.select { |action| action.resources.any? }

      def initialize(name)
        @name = name
      end

      def verb = ALL.dig(name, :verb)
      def arguments = ALL.dig(name, :arguments)
      def takes?(argument) = arguments.include?(argument)
      def resources = @resources ||= Resource.all.select { |resource| resource.offers?(self) }

      def as_json(*)
        { name: name, description: ALL.dig(name, :description),
          inputSchema: { type: "object", properties: argument_schemas, required: [ :resource, *arguments & [ :id ] ] },
          annotations: { readOnlyHint: verb == "GET", destructiveHint: name.in?(%i[ update destroy ]) } }
      end

      def call(arguments, client_request_env) = Call.new(self, arguments, client_request_env).result

      private
        def argument_schemas
          nested_resource_names = resources.select(&:nested?).map(&:name)
          parent_id = { type: "string", description: "The id of the record that a nested resource belongs to. Needed by #{nested_resource_names.to_sentence}." }

          { resource: { type: "string", enum: resources.map(&:name), description: "The resource, by name." },
            parent_id: (parent_id if nested_resource_names.any?),
            **ARGUMENT_SCHEMAS.slice(*arguments) }.compact
        end
    end
  end
end
