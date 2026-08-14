class Fusion::Agent::Engagement::Failure < Fusion::Agent::Record

  belongs_to :engagement, class_name: "Fusion::Agent::Engagement"

  # What the provider said, for the person to read and quote. The Ruby class name is ours,
  # not theirs, and means nothing to them, so only the message travels — a failure with
  # nothing to say falls back to naming the class, which beats an empty box.
  def detail = error_message.presence || error_class

  # Another go at the turn this failure ended. The stamp is what stops the conversation
  # showing the error while the new attempt runs; the row itself stays, because a failure
  # that happened is worth keeping whether or not the retry saved it. A retry that fails
  # again writes a fresh unstamped row, so the error comes back.
  def retry!
    update!(retried_at: Time.current)
    engagement.generate_agent_response_later
  end
end
