# Be sure to restart your server when you modify this file.

# The browser runs only the scripts this application serves, or loads over HTTPS, and
# the inline scripts that carry the request's nonce. A script injected into a page
# carries no nonce, so it does not run.
# See the Securing Rails Applications Guide for more information:
# https://guides.rubyonrails.org/security.html#content-security-policy-header

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self, :https
    policy.font_src    :self, :https, :data
    policy.img_src     :self, :https, :data, :blob
    policy.object_src  :none
    policy.script_src  :self, :https
    # Views set style attributes, so inline styles stay allowed.
    policy.style_src   :self, :https, :unsafe_inline
  end

  # The nonce stays the same for the whole session, so the inline scripts on a page that
  # Turbo fetches still run on the page it was loaded into. It is kept in the session
  # rather than taken from the session id, which is blank until the session is first
  # written, and a blank nonce lets no inline script run.
  config.content_security_policy_nonce_generator = ->(request) { request.session[:content_security_policy_nonce] ||= SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w(script-src)

  # Adds the nonce to `javascript_tag`, `javascript_include_tag` and the importmap tags.
  config.content_security_policy_nonce_auto = true
end
