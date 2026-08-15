# The signed-in user's own conversation threads — scoped to Current.user by
# construction, gated by the same conversation audience as the panes.
class ConversationsController < ApplicationController
  # A no-op where the app already authorizes app-wide; the asking either way.
  include FusionPolicy::Authorizable

  layout -> { request.headers["Turbo-Frame"].present? ? false : "auto" }

  def index
    authorize! Current.user, action: :conversation_visible_to
    @engagements = Current.user.conversations.order(updated_at: :desc).limit(100)
  end

  # New must fork even while the latest thread is open — engage_agent!, not the
  # find-or-start start_conversation!. An empty engagement costs no tokens.
  def create
    authorize! Current.user, action: :conversation_editable_by
    engagement = Current.user.engage_agent!(Current.user.conversation_agent_class)
    redirect_to fusion_agent_engagement_path(engagement)
  end

  def _prefixes
    super | [ "auto" ]
  end
end
