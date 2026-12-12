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

  def reply_placeholder(dictation:)
    keys = [ "Enter to send", "Shift+Enter for a new line", ("hold Space to dictate" if dictation) ]
    "Write a reply…  (#{keys.compact.join(", ")})"
  end

  # Space is held anywhere on the page, and a key let go in another window never
  # reaches this one, so the window losing focus ends the recording too.
  def dictation_data
    { controller: "dictation",
      dictation_live_value: Fusion::Agent.live_dictation?,
      dictation_worklet_value: asset_path("worklets/dictation_capture.js"),
      action: "keydown.space@document->dictation#holdSpace keydown@document->dictation#typing " \
              "keyup.space@document->dictation#release blur@window->dictation#release" }
  end
end
