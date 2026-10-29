# Sign in with Google (the google_sign_in gem). The sign-in page shows the button
# disabled until both are set. Create the client in the Google Auth Platform
# (https://console.cloud.google.com/auth/clients), a "Web application" with the
# authorized redirect URI https://<your host>/google_sign_in/callback. The Users and
# Access Control guide has every step, under "Setting Up Google".
Rails.application.configure do
  config.google_sign_in.client_id = ENV["GOOGLE_CLIENT_ID"].presence
  config.google_sign_in.client_secret = ENV["GOOGLE_CLIENT_SECRET"].presence
end
