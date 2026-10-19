# How people get in.
Rails.application.configure do
  # Anyone may create an account at /user/new. When false, an invitation is the only
  # way in: the sign-up page refuses, and Google signs in existing users only.
  config.fusion_user.enable_direct_sign_up = true

  # The "Sign in with Google" button. It also needs GOOGLE_CLIENT_ID and
  # GOOGLE_CLIENT_SECRET (config/initializers/google_sign_in.rb).
  config.fusion_user.enable_google_sign_in = true

  # The email domains an account may be created for, by signing up or through Google,
  # exactly as written: "fusionframe.work" does not admit mail.fusionframe.work.
  # Empty allows any address. Invitations and existing users are not limited.
  config.fusion_user.allowed_sign_up_email_domains = []
end
