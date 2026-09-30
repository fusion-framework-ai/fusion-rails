require "fusion_uuid_keys/primary_key_default"
require "fusion_uuid_keys/bulk_insert_default"
require "fusion_uuid_keys/suppress_postgres_uuid_default"
require "fusion_uuid_keys/railtie" if defined?(Rails::Railtie)

module FusionUuidKeys
end
