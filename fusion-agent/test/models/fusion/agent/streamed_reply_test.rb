require "test_helper"

class Fusion::Agent::StreamedReplyTest < ActiveSupport::TestCase
  Chunk = Struct.new(:content, :message)

  setup do
    @conversation = fusion_agent_engagements(:barrets_conversation)
    @engager = @conversation.engager
    @message = fusion_agent_messages(:reply_before_the_tool)
    @reply = Fusion::Agent::StreamedReply.new(@conversation)
  end

  test "the pane is sent everything written so far, as markdown" do
    freeze_time
    shown = capture_turbo_stream_broadcasts(@engager) do
      @reply << Chunk.new("**Miami** is", @message)
      travel 1.second
      @reply << Chunk.new(" sunny.", @message)
    end

    assert_equal [ "update" ], shown.map { |stream| stream["action"] }.uniq
    assert_equal [ dom_id(@conversation, :streamed_reply) ], shown.map { |stream| stream["target"] }.uniq
    assert_equal [ "Miami is", "Miami is sunny." ], shown.map { |stream| text_of(stream) }
    assert_equal "Miami", shown.last.at_css("template").inner_html[%r{<strong>(.*?)</strong>}, 1]
  end

  test "the text names the message it will be saved as, so the page knows when that has arrived" do
    shown = capture_turbo_stream_broadcasts(@engager) { @reply << Chunk.new("Sunny.", @message) }

    assert_includes shown.sole.at_css("template").inner_html, %(data-message="#{dom_id(@message)}")
  end

  test "pieces arriving faster than the interval wait for the next showing" do
    freeze_time
    shown = capture_turbo_stream_broadcasts(@engager) do
      @reply << Chunk.new("Miami", @message)
      @reply << Chunk.new(" is", @message)
      travel 1.second
      @reply << Chunk.new(" sunny.", @message)
    end

    assert_equal [ "Miami", "Miami is sunny." ], shown.map { |stream| text_of(stream) }
  end

  test "the model's next message in the turn starts again from nothing" do
    after_the_tool = fusion_agent_messages(:reply_after_the_tool)

    shown = capture_turbo_stream_broadcasts(@engager) do
      @reply << Chunk.new("Let me look.", @message)
      @reply << Chunk.new("Miami is sunny.", after_the_tool)
    end

    assert_equal [ "Let me look.", "Miami is sunny." ], shown.map { |stream| text_of(stream) }
  end

  test "a piece with no text, such as part of a tool call, shows nothing" do
    shown = capture_turbo_stream_broadcasts(@engager) { @reply << Chunk.new(nil, @message) }

    assert_empty shown
  end

  test "text that cannot be rendered is reported, and the turn goes on without showing any more" do
    renderer = Fusion::Agent.markdown_renderer
    Fusion::Agent.markdown_renderer = ->(*) { raise "no renderer" }
    reported = capture_error_reports do
      @reply << Chunk.new("Miami", @message)
      travel 1.second
      @reply << Chunk.new(" is sunny.", @message)
    end

    assert_equal 1, reported.size
  ensure
    Fusion::Agent.markdown_renderer = renderer
  end

  private
    def dom_id(...) = ActionView::RecordIdentifier.dom_id(...)

    def text_of(stream) = Nokogiri::HTML5.fragment(stream.at_css("template").inner_html).text.strip
end
