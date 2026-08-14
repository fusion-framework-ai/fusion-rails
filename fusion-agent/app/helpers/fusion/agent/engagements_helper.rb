module Fusion::Agent::EngagementsHelper
  # The working phases (Fusion::Agent::Engagement#current_activity) in the words a human
  # watches — short in the chat, subject-flavoured over the document. One vocabulary
  # everywhere: the phases are the agent roles, so the status line teaches the
  # system's real shape while it works.
  def agent_activity_label(activity)
    { thinking: "Thinking…", researching: "Researching…",
      drafting: "Drafting…", polishing: "Polishing…" }[activity]
  end

  def agent_activity_message(activity, subject)
    case activity
    when :thinking    then "Thinking…"
    when :researching then "Researching current facts…"
    when :drafting    then "Drafting your #{subject}…"
    when :polishing   then "Polishing the English…"
    end
  end
end
