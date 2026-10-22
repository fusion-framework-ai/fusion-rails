# The parts of a JSON:API document the templates build from a record: its resource
# object and the records an include asks for. The shape follows
# https://jsonapi.org/format/; what a record holds is its Auto::Representation, so a
# JSON:API client reads what the simple API and the pages show.
module AutoJsonApiHelper
  def jsonapi_type(model_class) = AutoController::JsonApi.type_of(model_class)

  # The resource object of a record: type, id, attributes, relationships and its own
  # link. A record of another model, an included one, takes that model's own
  # declarations, as its own endpoint would show it.
  def jsonapi_resource(record, representation: Auto::Representation.new(record))
    type = jsonapi_type(record.class)
    fields = jsonapi_fields[type]
    keep = ->(name) { fields.nil? || fields.include?(name.to_s) }

    references = representation.references
    keys = references.keys.flat_map { |reflection| [ reflection.foreign_key.to_sym, (reflection.foreign_type.to_sym if reflection.polymorphic?) ] }
    attributes = representation.attributes.except(*keys, :id, :type, record.class.inheritance_column.to_sym)
    attributes[:created_at] = record.created_at&.utc if record.respond_to?(:created_at)
    attributes[:updated_at] = record.updated_at&.utc if record.respond_to?(:updated_at)

    relationships = {}
    references.each do |reflection, associated|
      next unless keep.(reflection.name)

      relationship = { data: associated && { type: jsonapi_type(associated.class), id: associated.id.to_s } }
      url = associated && record_url_for(associated)
      relationship[:links] = { related: url } if url
      relationships[reflection.name] = relationship
    end
    representation.collections.each do |association|
      url = nested_index_url_for(record, association)
      relationships[association.name] = { links: { related: url } } if url && keep.(association.name)
    end

    resource = { type: type, id: record.id.to_s, attributes: attributes.select { |name, _| keep.(name) } }
    resource[:relationships] = relationships if relationships.any?
    url = record_url_for(record)
    resource[:links] = { self: url } if url
    resource
  end

  def jsonapi_primary_resource(record)
    jsonapi_resource(record, representation: Auto::Representation.new(record, controller: controller.class))
  end

  # Each record an include names, once, from the records the user may see.
  def jsonapi_included(records)
    names = jsonapi_includes
    return [] if names.empty?

    related = records.flat_map do |record|
      Auto::Representation.new(record, controller: controller.class).references
        .select { |reflection, associated| associated && names.include?(reflection.name.to_s) }.values
    end
    related.uniq { |associated| [ associated.class.base_class.name, associated.id ] }.map { |associated| jsonapi_resource(associated) }
  end

  # first, and prev and next where there is such a page, keeping the query.
  def jsonapi_page_links(pagination)
    page_url = ->(number) { url_for(only_path: false, params: request.query_parameters.merge("page" => { "number" => number.to_s })) }
    links = { self: request.original_url, first: page_url.(1) }
    links[:prev] = page_url.(pagination[:current_page] - 1) if pagination[:has_prev]
    links[:next] = page_url.(pagination[:current_page] + 1) if pagination[:has_next]
    links
  end
end
