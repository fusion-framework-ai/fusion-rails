# RFC 9728 fixes the document's keys.
class User::Oauth::ProtectedResourcesController < ApplicationController
  skip_after_action :verify_fusion_authorization, raise: false
  allow_unauthenticated_access

  def show
    render json: { resource: [ request.base_url, params[:path] ].compact.join("/"), authorization_servers: [ request.base_url ],
      scopes_supported: %w[ read write ], bearer_methods_supported: %w[ header ] }
  end
end
