# A controller that borrows the auto prefix for its HTML does not answer JSON here.
# Raised from a template, this reaches a client as 406; a test environment set to
# show_exceptions = :rescuable re-raises it instead.
raise ActionController::UnknownFormat unless controller.class.try(:api) || controller.class.try(:mcp_actions).present?

json.partial! record_partial_for(resource), record: resource, controller_model.model_name.element.to_sym => resource
