class Fusion::Agent::Engagement::Conclusion < Fusion::Agent::Record

  # Concluding touches the engagement (and through it the engager), so the
  # conversation UI re-renders without the composer.
  belongs_to :engagement, class_name: "Fusion::Agent::Engagement", touch: true
end
