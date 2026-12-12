# The reply a model is still writing, shown in the conversation pane as it arrives. The
# pane shows it only until the reply is saved: nothing here is stored.
class Fusion::Agent::StreamedReply
  # Each showing renders everything written so far, so the pane is told ten times a
  # second at most, however fast the pieces arrive.
  INTERVAL = 0.1.seconds

  def initialize(engagement)
    @engagement = engagement
  end

  def <<(chunk)
    if chunk.content.present?
      restart(chunk.message) unless chunk.message == @message
      @text << chunk.content
      show if due?
    end
  end

  private
    # A turn that calls a tool has the model answer more than once, each a message of its own.
    def restart(message)
      @message = message
      @text = +""
      @shown_at = nil
    end

    def due?
      !@failed && (@shown_at.nil? || Time.current - @shown_at >= INTERVAL)
    end

    # Rendered whole each time, so a page opened halfway through a reply shows all of it.
    def show
      @shown_at = Time.current
      Turbo::StreamsChannel.broadcast_update_to @engagement.engager,
        target: ActionView::RecordIdentifier.dom_id(@engagement, :streamed_reply),
        partial: "fusion/agent/engagements/streamed_reply",
        locals: { message: @message, text: @text }
    rescue StandardError => error
      # Raised from here, the error would end a turn whose reply is still arriving whole.
      @failed = true
      Rails.error.report(error, handled: true)
    end
end
