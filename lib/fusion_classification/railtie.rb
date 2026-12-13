# frozen_string_literal: true

module FusionClassification
  class Railtie < Rails::Railtie
    # The application's classifications, and the treatment of each: a hash such as
    # { personal: :mask, internal: :keep }, set in an initializer.
    config.fusion_classification = ActiveSupport::OrderedOptions.new
    config.fusion_classification.treatments = {}

    initializer "fusion_classification.model" do
      ActiveSupport.on_load(:active_record) { include FusionClassification::Model }
    end

    # After the application's initializers, where it sets them, and before its models
    # load, which name them.
    initializer "fusion_classification.treatments", after: :load_config_initializers do |app|
      FusionClassification.treatments = app.config.fusion_classification.treatments
    end

    # FusionRails' railtie loads app/models at boot and after each reload, and each model
    # registers again as it loads.
    initializer "fusion_classification.reset" do |app|
      app.reloader.before_class_unload { FusionClassification.reset }
    end
  end
end
