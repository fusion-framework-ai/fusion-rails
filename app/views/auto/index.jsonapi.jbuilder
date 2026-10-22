raise ActionController::UnknownFormat unless controller.class.try(:api) == :jsonapi

json.data resources.map { |record| jsonapi_primary_resource(record) }
included = jsonapi_included(resources)
json.included included if included.any?
json.links jsonapi_page_links(pagination)
json.jsonapi { json.version AutoController::JsonApi::VERSION }
