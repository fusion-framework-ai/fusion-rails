require "test_helper"

class EmailLoggerTest < ActiveSupport::TestCase
  class GreetingMailer < ApplicationMailer
    def hello
      mail to: "ringo@example.com", subject: "Hello", body: "Hello."
    end
  end

  test "an email that is delivered is recorded" do
    assert_difference -> { OutboundEmail.count }, 1 do
      GreetingMailer.hello.deliver_now
    end
  end

  test "an email that is not delivered is not recorded" do
    performing = ActionMailer::Base.perform_deliveries
    ActionMailer::Base.perform_deliveries = false

    assert_no_difference -> { OutboundEmail.count } do
      GreetingMailer.hello.deliver_now
    end
  ensure
    ActionMailer::Base.perform_deliveries = performing
  end

  test "an email with two parts is recorded with both bodies" do
    email = EmailLogger.delivered_email(Mail.new do
      to "ringo@example.com"
      text_part { body "Hello." }
      html_part { content_type "text/html; charset=UTF-8"; body "<p>Hello.</p>" }
    end)

    assert_equal "Hello.", email.text_body
    assert_equal "<p>Hello.</p>", email.html_body
  end

  test "an email with one part is recorded with that body" do
    text = EmailLogger.delivered_email(Mail.new(to: "ringo@example.com", body: "Hello."))
    html = EmailLogger.delivered_email(Mail.new(to: "ringo@example.com", content_type: "text/html", body: "<p>Hello.</p>"))

    assert_equal [ "Hello.", nil ], [ text.text_body, text.html_body ]
    assert_equal [ nil, "<p>Hello.</p>" ], [ html.text_body, html.html_body ]
  end
end
