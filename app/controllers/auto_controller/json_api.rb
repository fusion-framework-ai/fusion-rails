class AutoController
  # The JSON:API face of a resource whose model declared `api: :jsonapi`
  # (https://jsonapi.org/format/, version 1.1). The actions are the simple API's; this
  # checks a request against the specification, turns its document and its query into
  # the params those actions read, and answers each failure with an error object.
  module JsonApi
    extend ActiveSupport::Concern

    MEDIA_TYPE = "application/vnd.api+json"
    VERSION = "1.1"

    included do
      before_action :refuse_jsonapi_media_type_parameters, :refuse_unsupported_query, :unpack_jsonapi_document, if: :jsonapi_request?
      after_action :vary_on_accept, if: :jsonapi_request?
      rescue_from ActiveRecord::RecordNotFound, with: :render_jsonapi_not_found
      rescue_from ActionController::BadRequest, with: :render_jsonapi_bad_request
      helper_method :jsonapi_fields, :jsonapi_includes
    end

    # The type of a record in a document: its model's plural route name, whichever
    # controller serves it, so one kind of record has one type everywhere.
    def self.type_of(model_class) = model_class.base_class.model_name.route_key

    private

    def jsonapi_request?
      request.format.symbol == :jsonapi
    end

    # Only ext and profile may qualify the media type. This server supports no
    # extension, so ext is refused too; a profile is ignored, as the specification allows.
    def refuse_jsonapi_media_type_parameters
      if request.content_mime_type&.symbol == :jsonapi && unsupported_media_parameters?(request.content_type)
        render_jsonapi_error :unsupported_media_type, "Unsupported media type", "The JSON:API media type takes no parameter but profile."
      elsif request.content_mime_type && request.raw_post.present? && request.content_mime_type.symbol != :jsonapi
        render_jsonapi_error :unsupported_media_type, "Unsupported media type", "Send the document as #{MEDIA_TYPE}."
      elsif accept_entries.any? && accept_entries.all? { |entry| unsupported_media_parameters?(entry) }
        render_jsonapi_error :not_acceptable, "Not acceptable", "The JSON:API media type takes no parameter but profile."
      end
    end

    def accept_entries
      request.headers["Accept"].to_s.split(",").map(&:strip).select { |entry| entry.start_with?(MEDIA_TYPE) }
    end

    def unsupported_media_parameters?(media_type)
      media_type.to_s.split(";").drop(1).map { |parameter| parameter.split("=").first.strip.downcase }.any? { |name| name != "profile" }
    end

    # Every query parameter is one the specification names and this server supports.
    # The rest, sort included, is answered 400, as the specification requires.
    def refuse_unsupported_query
      request.query_parameters.each do |name, value|
        case name
        when "filter" then refuse_unknown_filters(value)
        when "page" then refuse_unknown_page_parameters(value)
        when "include" then refuse_unknown_includes(value)
        when "fields" then raise_query_error(name, "fields takes fields[<type>].") unless value.is_a?(Hash)
        when "sort" then raise_query_error(name, "Sorting is not supported.")
        else raise_query_error(name, "#{name} is not a parameter of this API.")
        end
      end
      translate_query
    end

    def refuse_unknown_filters(filters)
      raise_query_error("filter", "filter takes filter[q] and filter[<enum>].") unless filters.is_a?(Hash)
      allowed = [ "q", *model.defined_enums.keys ]
      unknown = filters.keys - allowed
      raise_query_error("filter[#{unknown.first}]", "#{unknown.first} is not a filter of #{JsonApi.type_of(model)}.") if unknown.any?
    end

    def refuse_unknown_page_parameters(page)
      raise_query_error("page", "page takes page[number].") unless page.is_a?(Hash) && (page.keys - %w[ number ]).empty?
    end

    def refuse_unknown_includes(value)
      jsonapi_includes.each do |path|
        next if includable_relationships.include?(path)

        raise_query_error("include", "#{path} cannot be included. Include takes a belongs_to relationship of #{JsonApi.type_of(model)}.")
      end
    end

    # The filters and the page become the params the index already reads.
    def translate_query
      filters = request.query_parameters["filter"] || {}
      params[:q] = filters["q"] if filters.key?("q")
      model.defined_enums.each_key { |enum| params[enum] = filters[enum] if filters.key?(enum) }
      params[:page] = request.query_parameters.dig("page", "number") if request.query_parameters["page"]
    end

    def jsonapi_includes
      request.query_parameters["include"].to_s.split(",").map(&:strip).reject(&:empty?)
    end

    # The belongs_to relationships a record shows, by name: the only ones include takes.
    def includable_relationships
      @includable_relationships ||= reference_associations.map(&:to_s)
    end

    # The fields asked for, by type. A type the client does not name keeps every field.
    def jsonapi_fields
      fields = request.query_parameters["fields"]
      return {} unless fields.is_a?(Hash)

      fields.transform_values { |names| names.to_s.split(",").map(&:strip) }
    end

    # A write's document becomes the keyed body the simple API's actions read: its
    # attributes, and the key of each belongs_to it sets through relationships.
    def unpack_jsonapi_document
      return unless action_name.in?(%w[ create update ])

      data = params[:data]
      raise ActionController::BadRequest, "The document has no data object." unless data.is_a?(ActionController::Parameters)
      return render_jsonapi_error(:conflict, "Type mismatch", "This endpoint takes #{JsonApi.type_of(model)}.", pointer: "/data/type") unless data[:type] == JsonApi.type_of(model)

      if action_name == "create" && data.key?(:id)
        return render_jsonapi_error(:forbidden, "Client-generated id", "This server assigns the id.", pointer: "/data/id")
      end
      if action_name == "update" && data[:id].to_s != params[:id].to_s
        return render_jsonapi_error(:conflict, "Id mismatch", "The document's id is not the URL's.", pointer: "/data/id")
      end

      body = data.fetch(:attributes, ActionController::Parameters.new).to_unsafe_h
      relationship_keys(data[:relationships]).each { |key, value| body[key] = value }
      params[model.model_name.param_key] = body
    end

    def relationship_keys(relationships)
      return {} if relationships.blank?
      raise ActionController::BadRequest, "relationships must be an object." unless relationships.is_a?(ActionController::Parameters)

      relationships.to_unsafe_h.each_with_object({}) do |(name, relationship), keys|
        reflection = model.reflect_on_association(name.to_sym)
        raise ActionController::BadRequest, "#{name} is not a belongs_to relationship of #{JsonApi.type_of(model)}." unless reflection&.belongs_to?

        linkage = relationship.is_a?(Hash) ? relationship["data"] : :missing
        raise ActionController::BadRequest, "relationships.#{name} needs data." if linkage == :missing

        keys[reflection.foreign_key] = linkage && linkage["id"]
        keys[reflection.foreign_type] = linkage && model_for_type(linkage["type"])&.polymorphic_name if reflection.polymorphic?
      end
    end

    def model_for_type(type)
      ActiveRecord::Base.descendants.find { |klass| !klass.abstract_class? && JsonApi.type_of(klass) == type }
    end

    def render_jsonapi_errors_for(record)
      errors = record.errors.map do |error|
        pointer =
          if error.attribute == :base then "/data"
          elsif model.reflect_on_association(error.attribute) then "/data/relationships/#{error.attribute}"
          else "/data/attributes/#{error.attribute}"
          end
        { status: "422", title: "Invalid #{error.attribute.to_s.humanize(capitalize: false)}", detail: error.full_message, source: { pointer: pointer } }
      end
      render_jsonapi_document({ errors: errors }, status: :unprocessable_entity)
    end

    def render_jsonapi_error(status, title, detail, pointer: nil, parameter: nil)
      code = Rack::Utils.status_code(status)
      error = { status: code.to_s, title: title, detail: detail }
      error[:source] = { pointer: pointer } if pointer
      error[:source] = { parameter: parameter } if parameter
      render_jsonapi_document({ errors: [ error ] }, status: status)
    end

    def render_jsonapi_document(document, status:)
      render json: document.merge(jsonapi: { version: VERSION }), status: status, content_type: MEDIA_TYPE
    end

    def raise_query_error(parameter, detail)
      raise QueryError.new(parameter, detail)
    end

    def render_jsonapi_not_found(error)
      raise error unless jsonapi_request?

      render_jsonapi_error :not_found, "Not found", "No #{JsonApi.type_of(model).singularize} has that id."
    end

    def render_jsonapi_bad_request(error)
      raise error unless jsonapi_request?

      if error.is_a?(QueryError)
        render_jsonapi_error :bad_request, "Unsupported query parameter", error.message, parameter: error.parameter
      else
        render_jsonapi_error :bad_request, "Bad request", error.message
      end
    end

    def vary_on_accept
      response.headers["Vary"] = [ response.headers["Vary"], "Accept" ].compact.join(", ")
    end

    # A query parameter this server does not take, named so the error points at it.
    class QueryError < ActionController::BadRequest
      attr_reader :parameter

      def initialize(parameter, detail)
        @parameter = parameter
        super(detail)
      end
    end
  end
end
