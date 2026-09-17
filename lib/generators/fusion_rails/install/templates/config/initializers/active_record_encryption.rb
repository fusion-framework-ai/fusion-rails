# Active Record Encryption keys come from the environment, like every other secret
# in a fusion app: fusion new writes development and test values into .env, and
# production sets its own (`bin/rails db:encryption:init` prints fresh ones). An
# app that encrypts nothing needs none; Rails raises on the first encrypt without them.
Rails.application.configure do
  config.active_record.encryption.primary_key = ENV["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"]
  config.active_record.encryption.deterministic_key = ENV["ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY"]
  config.active_record.encryption.key_derivation_salt = ENV["ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"]

  # Fixtures hold plain values; the loader encrypts them for encrypted columns.
  config.active_record.encryption.encrypt_fixtures = true

  # A column encrypted after it had rows, and a change log written before, hold
  # plaintext; reading it as it is beats raising on every page that shows it.
  config.active_record.encryption.support_unencrypted_data = true
end
