# frozen_string_literal: true

module FusionLifecycle
  class Railtie < Rails::Railtie
    initializer "fusion_lifecycle.model" do
      ActiveSupport.on_load(:active_record) { include FusionLifecycle::Model }
    end
  end
end
