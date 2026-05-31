# frozen_string_literal: true

module FusionPolicy
  class Railtie < Rails::Railtie
    initializer 'fusion_policy.model' do
      ActiveSupport.on_load(:active_record) { include FusionPolicy::Model }
    end

    initializer 'fusion_policy.locales' do |app|
      app.config.i18n.load_path += Dir[File.expand_path('../../config/locales/*.yml', __dir__)]
    end
  end
end
