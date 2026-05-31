# frozen_string_literal: true

module FusionPolicy
  # Sentinel returned by a field reader when the viewer may not read the field.
  # Mirrors Ash's %Ash.ForbiddenField{}: renders as "[restricted]", serialises
  # to nil, and is blank — so it never raises and never leaks the real value.
  class ForbiddenField
    def to_s = '[restricted]'
    def inspect = '#<FusionPolicy::ForbiddenField>'
    def as_json(*) = nil
    def to_json(*) = 'null'
    def blank? = true
    def present? = false
    def nil? = true
    def ==(other) = other.is_a?(ForbiddenField)
  end
end
