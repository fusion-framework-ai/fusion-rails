# The abstract base of every agent table. The gem knows nothing of tenancy or any
# other host concern — instead each concrete class announces itself through a load
# hook, and the host mixes in whatever its records need:
#
#   ActiveSupport.on_load(:fusion_agent_record) do
#     include Tenantable unless self == Fusion::Agent::LlmModel
#   end
class Fusion::Agent::Record < ApplicationRecord
  self.abstract_class = true

  def self.inherited(subclass)
    super
    ActiveSupport.run_load_hooks(:fusion_agent_record, subclass)
  end
end
