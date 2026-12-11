# What a person said, as text for the reply form. The provider is asked while the
# person waits, and the recording is not kept.
class Fusion::Agent::Dictation
  MAXIMUM_SIZE = 10.megabytes

  class TooLong < Fusion::Agent::Error
    def message = "That recording is too long. Dictate a shorter message."
  end

  def initialize(audio, engagement:)
    @audio = audio
    @engagement = engagement
  end

  def text
    if @audio.size > MAXIMUM_SIZE
      raise TooLong
    else
      transcription.text.to_s.strip
    end
  end

  private
    # RubyLLM writes the usage row. It belongs to no chat, so it is owned by the
    # cost center the conversation's own spend charges to.
    def transcription
      RubyLLM.transcribe(attachment, model: Fusion::Agent.dictation_model, owner: @engagement.cost_center,
        provider_options: provider_options)
    end

    # The browser says the recording is audio. From its .webm name alone, RubyLLM
    # would send it as video.
    def attachment
      RubyLLM::Attachment.new(@audio, filename: @audio.original_filename, mime_type: @audio.content_type)
    end

    # ElevenLabs writes sounds into the text, such as "(laughs)", unless asked not to.
    def provider_options
      if RubyLLM.models.find(Fusion::Agent.dictation_model).provider == "elevenlabs"
        { tag_audio_events: false }
      else
        {}
      end
    end
end
