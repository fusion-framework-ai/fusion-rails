# frozen_string_literal: true

module FusionClassification
  class Railtie < Rails::Railtie
    # The application's classifications, and the treatment of each: a hash such as
    # { pii: :mask, internal: :keep }, set in an initializer.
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

    initializer "fusion_classification.loader" do |app|
      FusionClassification.loader = lambda do
        models = app.root.join("app/models")
        Rails.autoloaders.main.eager_load_dir(models.to_s) if !app.config.eager_load && models.directory?
      end

      app.reloader.before_class_unload { FusionClassification.reset }
    end
  end
end
