namespace :fusion_policy do
  desc "List the models shown by auto views that declare no policy, and so are refused"
  # bin/rails fusion_policy:missing
  #
  # An auto controller refuses every action on a model without a policy. Give each
  # model listed one: `policy everything: :anyone` keeps it open to every signed-in
  # user, as it was before a policy was required.
  task missing: :environment do
    Rails.application.eager_load!
    controllers = ActionController::Base.descendants.select { |controller| controller.respond_to?(:model) }
    models = controllers.filter_map { |controller| controller.model if controller.model.is_a?(Class) }.uniq

    missing = models.reject { |model| AutoController::Authorizable.policy_defined?(model) }.map(&:name).sort
    if missing.empty?
      puts "Every model shown by auto views declares a policy."
    else
      puts "These models declare no policy, so their pages refuse every action:"
      missing.each { |name| puts "  #{name}" }
      puts "To keep one open to every signed-in user, add `policy everything: :anyone` to it."
    end
  end
end
