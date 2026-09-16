class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # What the auto_controller and money generators inject. `policy` arrives through
  # the fusion_policy railtie.
  include AutoControllable
  include Monetary
end
