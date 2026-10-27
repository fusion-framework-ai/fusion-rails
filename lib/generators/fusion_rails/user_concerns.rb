# frozen_string_literal: true

module FusionRails
  # Each generator that gives User a capability writes it as a concern in
  # app/models/user/ and adds the concern to User's one include line:
  #
  #   include Authenticatable, Role, Deactivatable, Contactable, Invitable
  #
  # An app whose User declares a capability inline, from an earlier version, keeps it
  # there: a concern holding the same declarations would declare them twice.
  module UserConcerns
    USER_MODEL = "app/models/user.rb"

    # Whether User, or any concern of User's, already holds the text.
    def user_declares?(text)
      files = [ USER_MODEL, *Dir.glob("app/models/user/*.rb", base: destination_root) ]
      files.any? do |file|
        path = File.join(destination_root, file)
        File.exist?(path) && (text.is_a?(Regexp) ? File.read(path).match?(text) : File.read(path).include?(text))
      end
    end

    def include_user_concern(name)
      content = File.read(File.join(destination_root, USER_MODEL))
      return if content.match?(/^\s*include\b.*\b#{name}\b/)

      if (line = content[/^  include [A-Z]\w*(?:, [A-Z]\w*)*\n/])
        gsub_file USER_MODEL, line, "#{line.chomp}, #{name}\n"
      else
        inject_into_file USER_MODEL, "  include #{name}\n", after: /class User < ApplicationRecord\n/
      end
    end

    # A declaration that belongs in User itself goes under the include line, a blank
    # line apart, so the concerns stay the first thing User says.
    def inject_into_user(text)
      include_line = /^  include [A-Z]\w*(?:, [A-Z]\w*)*\n/
      if File.read(File.join(destination_root, USER_MODEL)).match?(include_line)
        inject_into_file USER_MODEL, "\n#{text}", after: include_line
      else
        inject_into_file USER_MODEL, text, after: /class User < ApplicationRecord\n/
      end
    end
  end
end
