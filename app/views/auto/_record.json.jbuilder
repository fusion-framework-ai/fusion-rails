representation = Auto::Representation.new(record, controller: controller.class)

json.id record.id
json.type record.class.name

json.merge! representation.attributes

# The foreign key stays above; this is the record it points at, enough to read a
# list without a second request and to walk to the parent. A polymorphic reference
# names its class too, as the type column does, so a client can write it back.
representation.references.each do |reflection, associated|
  reference = associated && { id: associated.id, name: representation.display_of(associated), url: record_url_for(associated) }
  reference = { type: associated.class.polymorphic_name }.merge(reference) if reference && reflection.polymorphic?
  json.set! reflection.name, reference
end

json.url record_url_for(record)
json.created_at record.created_at&.utc if record.respond_to?(:created_at)
json.updated_at record.updated_at&.utc if record.respond_to?(:updated_at)

# One link per collection the show page tabs, only where a nested controller
# draws the route.
representation.collections.each do |association|
  url = nested_index_url_for(record, association)
  json.set! :"#{association.name}_url", url if url
end
