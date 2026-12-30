class AutoController
  # The JSON face of a resource whose model declared `api:`. Same controller, same
  # routes, same scope, checks and permit as the HTML; only the answer differs. index
  # and show render through prefix lookup exactly as the HTML views do — an app's
  # people/show.json.jbuilder wins over the gem's auto/show.json.jbuilder — and the
  # writing actions render show or the record's errors.
  module Api
    extend ActiveSupport::Concern

    ACTIONS = %w[ index show create update destroy ].freeze

    included do
      before_action :refuse_json_without_api, :fold_flat_body
      helper_method :mcp_call?
    end

    private

    def api_request?
      request.format.symbol.in?(%i[ json jsonapi ])
    end

    # A resource with no api:, a request for the style it did not declare, or an
    # action with no JSON (new, edit), refuses before
    # any query or check: 406, rather than the gem's generic template answering for
    # a model that never asked. Authentication has already run by now. An action the
    # model offers with mcp: answers an MCP client's call whatever api: says.
    def refuse_json_without_api
      return unless api_request?

      style = request.format.symbol == :jsonapi ? :jsonapi : :simple
      head :not_acceptable unless (self.class.api == style && action_name.in?(ACTIONS)) || mcp_call?
    end

    # Auto::McpController marks the request it hands on, in the Rack environment, where
    # no header a client sends can reach.
    def mcp_call?
      request.env[Auto::McpController::CALL] == true && request.format.json? && action_name.to_sym.in?(self.class.mcp_actions)
    end

    # A flat body is the keyed body without its key. It is folded under the model's
    # param key by the permit list — the same filter the keyed body meets — so a
    # money column or a virtual attribute arrives the way a column does.
    def fold_flat_body
      return unless api_request? && request.content_mime_type&.json?

      key = model.model_name.param_key
      params[key] = params.slice(*permitted_keys) unless params.key?(key)
    end

    def permitted_keys
      permitted_params.flat_map { |entry| entry.is_a?(Hash) ? entry.keys : entry }
    end

    # The belongs_to behind the columns a record shows, preloaded by the index so a
    # page of records is not a query per row for its parents.
    def reference_associations
      @reference_associations ||= self.class.table_attributes.filter_map do |attribute|
        Auto::ModelIntrospection.association_behind(model, attribute)&.name
      end
    end

    # ActiveModel::Errors#as_json is already { field: [ messages ] }.
    def render_api_errors
      return render_jsonapi_errors_for(resource) if jsonapi_request?

      render json: resource.errors, status: :unprocessable_entity
    end

    # JSON:API pages through the document's links instead.
    def set_next_page_link
      return unless pagination[:has_next] && !jsonapi_request?

      response.headers["Link"] = %(<#{next_page_url}>; rel="next")
    end

    # The query string travels as params:, never as url_for options: a client that
    # sent ?host= or ?controller= gets its own query back, not a rewritten URL.
    def next_page_url
      url_for(action: :index, format: :json, only_path: false,
              params: request.query_parameters.except("page").merge(page: pagination[:current_page] + 1))
    end
  end
end
