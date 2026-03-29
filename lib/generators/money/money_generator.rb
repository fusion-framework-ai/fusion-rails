# frozen_string_literal: true

class MoneyGenerator < Rails::Generators::Base
  source_root File.expand_path('templates', __dir__)

  def create_initializer
    copy_file 'config/initializers/money.rb', 'config/initializers/money.rb'
  end

  def configure_application_record
    inject_into_class 'app/models/application_record.rb', 'ApplicationRecord', "  include Monetary\n", verbose: false
  end

  private

  def inject_into_class(path, klass, code, **options)
    return if File.read(File.join(destination_root, path)).include?(code.strip)

    super
  end
end
