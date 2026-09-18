# Answers one question about a reply: does it engage with the message it answers?
# Knows no domain — a message and a reply go in, a verdict comes back — so any app
# can engage it.
#
# Nobody calls it in conversation. Fusion::Agent::Engagement#generate_agent_response! runs it
# over the first reply of every human-facing conversation — the reply that decides
# whether the person trusts the agent — and a miss is regenerated once. First
# impressions are structural, not steerable: the failure this catches (a model losing
# the thread and answering as if the person had not spoken) ignores instructions by
# definition, so no prompt can be its guard.
class Fusion::Agent::Agents::ResponsivenessJudgeAgent < Fusion::Agent::Base
  has_role "You are a reviewer"
  has_job "judge whether a reply engages with the message it answers"

  additionally <<~RULES
    The verdict is yes when the reply engages with the substance of what the person
    said — even partially, even imperfectly. It is no only when the reply ignores
    them: it greets and restarts, asks for what they just gave, or answers something
    they never said. When unsure, yes.
  RULES

  answers_with_schema({
    type: "object",
    properties: { verdict: { type: "string", enum: %w[yes no] } },
    required: %w[verdict],
    additionalProperties: false
  })

  class << self
    def model
      Rails.application.config.fusion_agent.default_model
    end
  end
end
