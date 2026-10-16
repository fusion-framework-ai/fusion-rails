namespace :fusion_change do
  desc "Filter secrets out of change log rows written before fusion-rails 0.22.0"
  # bin/rails fusion_change:filter
  #
  # From 0.22.0 the change log writes "[FILTERED]" for a password digest, a token or any
  # other attribute in config.filter_parameters, except email. Rows written before that
  # hold the values. This rewrites them the same way, once, and leaves encrypted values,
  # which are ciphertext, as they are. It needs app/models/concerns/change_trackable.rb
  # from 0.22.0 or later.
  task filter: :environment do
    unless ApplicationRecord.respond_to?(:change_log_filter)
      abort "ChangeTrackable predates 0.22.0. Copy app/models/concerns/change_trackable.rb " \
            "from the fusion_change generator's templates first."
    end

    rewritten = 0
    Change.find_each do |change|
      model = change.record_type.safe_constantize || ApplicationRecord
      model = ApplicationRecord unless model.respond_to?(:change_log_filter)
      encrypted = Array(model.try(:encrypted_attributes)).map(&:to_s)
      filter = ->(name, value) { encrypted.include?(name) ? value : model.change_log_filter.filter_param(name, value) }

      logged = change.record_changes.to_h do |name, value|
        if change.action == "updated" && value.is_a?(Array)
          [ name, value.map { |side| filter.(name, side) } ]
        else
          [ name, filter.(name, value) ]
        end
      end

      next if logged == change.record_changes

      change.update_column(:record_changes, logged)
      rewritten += 1
    end

    puts "Filtered #{rewritten} change log #{rewritten == 1 ? "row" : "rows"}."
  end
end
