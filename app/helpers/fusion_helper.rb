module FusionHelper
  # Returns a daisyUI color token for a status value. Delegates to the model
  # class if it defines self.status_color(status), otherwise returns :info.
  def status_color(klass, status)
    klass.respond_to?(:status_color) ? klass.status_color(status.to_s) : :info
  end
end
