# The base controller of Mission Control, mounted at /jobs. Jobs carry their
# arguments, and the pages retry and discard them, so only an admin may open them.
class MissionControlController < ApplicationController
  before_action { head :forbidden unless Current.user&.admin? }
end
