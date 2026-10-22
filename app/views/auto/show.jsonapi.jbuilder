raise ActionController::UnknownFormat unless controller.class.try(:api) == :jsonapi

json.data jsonapi_primary_resource(resource)
included = jsonapi_included([ resource ])
json.included included if included.any?
json.links { json.self record_url_for(resource) }
json.jsonapi { json.version AutoController::JsonApi::VERSION }
