class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class
  connects_to database: { writing: :primary, reading: :primary_replica }

  # What the auto_controller and money generators inject. `policy` arrives through
  # the fusion_policy railtie.
  include AutoControllable
  include Monetary

  # The dummy has no change log, which fusion_change adds.
  def self.skip_change_tracking = nil
end
