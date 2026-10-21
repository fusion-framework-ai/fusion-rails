module Auto
  # One answer for every typeahead in the app: the records of a class, or of every
  # class a polymorphic association can point at, that the viewer may see and that
  # match what they typed. JSON rather than a frame, because the choice lands in
  # the form's fields, not on the page.
  class TypeaheadController < ApplicationController
    # The policy scope is the check here, as it is for the global search.
    skip_after_action :verify_fusion_authorization, raise: false

    PER_CLASS = 20
    QUERY_LENGTH = 100

    def index
      groups = models.map { |model| group_for(model) }
      # One class answers even with nothing, so the field can say No results; a
      # class among several that has nothing is left out of the list.
      groups.select! { |group| group[:records].any? } if params[:polymorphic_type].present?
      render json: { groups: groups }
    end

    private

    def models
      if params[:type].present? && params[:polymorphic_type].present?
        raise ActionController::BadRequest, "type and polymorphic_type are one or the other"
      elsif params[:polymorphic_type].present?
        Auto::ModelIntrospection.polymorphic_targets(params[:polymorphic_type].to_s.underscore).sort_by { |model| label_for(model) }
      else
        [ model_named(params[:type]) ]
      end
    end

    # Resolved by name against the application's models, never constantized: the
    # parameter is whatever the browser sent.
    def model_named(name)
      ActiveRecord::Base.descendants.find { |klass| !klass.abstract_class? && klass.name == name.to_s } ||
        raise(ActiveRecord::RecordNotFound, "no model named #{name.inspect}")
    end

    def group_for(model)
      records = records_for(model)
      {
        type: model.polymorphic_name,
        label: label_for(model),
        more: records.size > PER_CLASS,
        records: records.first(PER_CLASS).map { |record| { id: record.id, name: helpers.breadcrumb_label(record) } }
      }
    end

    # One row past the page says whether more exist, without counting a table.
    def records_for(model)
      scope = AutoController::Authorizable.visible(model.all).order(Auto::ModelIntrospection.display_order(model))
      scope = AutoController.search_in_scope(model, scope, query, through: includes_for(model)) if query.present?
      scope.limit(PER_CLASS + 1).to_a
    end

    def query
      @query ||= params[:q].to_s.strip.first(QUERY_LENGTH)
    end

    # The columns a model's own index searches through, when it has one. A subtype
    # is served by its base's controller.
    def includes_for(model)
      controller = AutoController.controller_for_model(model) || AutoController.controller_for_model(model.base_class)
      controller&.includes || []
    end

    def label_for(model)
      (AutoController.controller_for_model(model)&.display_name || model.model_name.human).pluralize
    end
  end
end
