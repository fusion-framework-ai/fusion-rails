class Fusion::Agent::GenerateResponseJob < ApplicationJob
  queue_as :default

  # One turn at a time. Per-engagement by default — generating a response is not
  # idempotent, so two turns of one conversation must never race — and under a shared
  # key when the agent declares one (Fusion::Agent::Base.limits_concurrency): agents whose
  # tools run ffmpeg and provider uploads serialize globally instead.
  limits_concurrency to: 1, group: "fusion_agent_turns",
    key: ->(engagement) { engagement.agent_class.concurrency_key || engagement.id }

  # RubyLLM already retries transient HTTP errors within a single turn. Generating a
  # response is not idempotent (it persists messages and runs tools), so on any error —
  # LLM or otherwise — we record the failed turn where the user is looking and stop
  # rather than retrying: a silently failed job leaves the conversation's waiting
  # spinner hanging forever.
  # No engagement (destroyed before the job ran, so its argument no longer
  # deserializes) means nowhere to record; nothing else is swallowed, so a host's
  # own failure in record_failure surfaces as a failed job rather than a silent one.
  discard_on StandardError do |job, error|
    job.record_failure(error) if job.engagement
  end

  def perform(engagement)
    engagement.generate_agent_response!
  end

  # An instance method rather than inlined in the discard block, so a host can wrap
  # how a dead turn's failure is written — discard handlers run outside any
  # around_perform the host added, so a tenanted app restores its tenant here.
  def record_failure(error)
    engagement.record_failure(error)
  end

  def engagement
    arguments.first
  end

  # Hosts extend the job the way they extend the records (see Fusion::Agent::Record) —
  # a tenanted app includes its tenancy concern and wraps record_failure.
  ActiveSupport.run_load_hooks(:fusion_agent_job, self)
end
