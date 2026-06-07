module Auto
  module Search
    extend self

    MIN_QUERY_LENGTH = 2
    DEFAULT_PER_GROUP = 5

    Group = Struct.new(:name, :model, :label, :icon, :records, keyword_init: true)

    def run(query, per_group: DEFAULT_PER_GROUP)
      query = query.to_s.strip
      return [] if query.length < MIN_QUERY_LENGTH

      AutoController.searchable_resources.filter_map do |resource|
        records = records_for(resource, query, per_group)
        next if records.blank?

        Group.new(
          name: resource[:name],
          model: resource[:model],
          label: resource[:controller].display_name&.pluralize || resource[:model].model_name.human.pluralize,
          icon: resource[:controller].sidebar_icon,
          records: records
        )
      end
    end

    private

    def records_for(resource, query, per_group)
      scope = resolve_scope(resource)
      return [] unless scope

      AutoController.search_in_scope(resource[:model], scope, query).limit(per_group).to_a
    rescue ActiveRecord::StatementInvalid, NoMethodError => e
      Rails.error.report(e, context: { component: "Auto::Search", resource: resource[:name] }, handled: true)
      []
    end

    def resolve_scope(resource)
      lambda = resource[:controller].scope
      model = resource[:model]
      return model.all unless lambda

      result = lambda.call
      case result
      when ActiveRecord::Relation
        result
      when ApplicationRecord
        association = association_name_on(result.class, model)
        association ? result.public_send(association) : nil
      when Class
        nil
      else
        model.all
      end
    end

    def association_name_on(parent_class, child_model)
      parent_class.reflect_on_all_associations(:has_many)
        .find { |a| a.klass == child_model }&.name
    end
  end
end
