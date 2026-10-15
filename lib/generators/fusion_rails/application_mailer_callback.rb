# frozen_string_literal: true

module FusionRails
  # fusion_user and fusion_email_tracking each give ApplicationMailer a callback and
  # the private method it calls. Whichever runs second joins the first: its callback
  # goes under the other's, and its method into the one private section.
  module ApplicationMailerCallback
    APPLICATION_MAILER = "app/mailers/application_mailer.rb"

    # The method's source is given unindented; a mailer that already defines it is
    # left alone.
    def add_application_mailer_callback(callback, method)
      content = File.read(File.join(destination_root, APPLICATION_MAILER))
      return if content.include?("def #{method[/def (\w+)/, 1]}")

      if (last_callback = content.scan(/^  (?:before|after|around)_action .*\n/).last)
        inject_into_file APPLICATION_MAILER, "  #{callback}\n", after: last_callback
      else
        inject_into_file APPLICATION_MAILER, "\n  #{callback}\n", after: "layout \"mailer\"\n"
      end

      method = method.gsub(/^(?=.)/, "    ")
      section = content.match?(/^\s*private$/) ? "\n#{method}" : "\n  private\n\n#{method}"
      inject_into_file APPLICATION_MAILER, section, before: /^end\s*\z/
    end
  end
end
