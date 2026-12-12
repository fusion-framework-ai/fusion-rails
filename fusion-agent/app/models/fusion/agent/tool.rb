class Fusion::Agent::Tool < RubyLLM::Tool
  # The one place where every tool gets the engager that owns the conversation,
  # plus app concerns (tenancy, authorization, instrumentation) when needed.
  # Subclasses use RubyLLM's `description` / `parameter` / `execute` DSL.
  #
  # A tool is three layers, each living with its owner:
  #
  #   logic       — a domain method on the model that owns the behaviour, written once
  #   access      — the engager's `delegate` line: each engager decides what doors it opens
  #   declaration — the `uses_auto_tool` call in the agent file: description and params
  #
  # Two agents exposing the same method repeat only the declaration, and that is
  # deliberate: a description is that agent's own copy, and two agents share copy no
  # more than two controllers share a view. When a tool genuinely is agent-neutral,
  # give the class a name once and `uses_tool` it from each agent:
  #
  #   # app/agents/tools/add_contact_tool.rb
  #   class AddContactTool <
  #     Fusion::Agent::Tool.exposing(:add_contact, "Record...", name: "The contact's name")
  #   end
  #
  # Not everything wants to be a tool. Tools suit turns where the model decides how
  # many calls to make and with what arguments — extraction, recording. A turn whose
  # whole deliverable is one piece of prose (a writer agent) contracts it with
  # `expects_output` and lands it in `after_agent_turn` instead: the return value is
  # the tool.
  #
  # This was briefly tried the other way. Writer agents were given a tool to hand
  # their work to an editor and answer with what came back; over nine turns they
  # skipped the call three times and answered empty four more. Work an agent must always
  # do is a declaration on the agent (Fusion::Agent::Base.output_edited_by), never a tool it is
  # asked to remember.

  # RubyLLM's Parameter has no enum; it is kept here and written into
  # #parameters_schema. `desc:` is the short form of `description:`.
  def self.parameter(name, enum: nil, desc: nil, **options)
    if desc && options.key?(:description)
      raise ArgumentError, "#{name}: give desc: or description:, not both"
    end

    allowed_values[name] = enum.map(&:to_s) if enum
    super(name, **{ description: desc }.compact, **options)
  end

  # A tool that puts a form in a conversation returns a link to the form when there is
  # no conversation (Fusion::Agent::McpServer), so its description differs there.
  singleton_class.attr_accessor :description_outside_conversation

  # Inherited, as RubyLLM's declared parameters are.
  def self.allowed_values
    @allowed_values ||= superclass.respond_to?(:allowed_values) ? superclass.allowed_values.dup : {}
  end

  # The schema the model is given for this tool's arguments. RubyLLM would derive one
  # from the same declarations, but only their types and descriptions survive that
  # trip — and it writes a `strict` key inside the schema, which isn't JSON Schema and
  # isn't where Anthropic reads it. So the declarations are spent here instead:
  # allowed values reach the model, and required parameters are marked as such.
  def parameters_schema
    { "type" => "object", "additionalProperties" => false,
      "properties" => declared_parameters.to_h { |name, parameter| [ name.to_s, property_for(name, parameter) ] },
      "required" => declared_parameters.select { |_, parameter| parameter.required }.keys.map(&:to_s) }
  end

  # Build a tool class that exposes one engager method to the model — the class
  # behind Fusion::Agent::Base.uses_auto_tool. Each parameter spec is either a
  # description string (a required string parameter) or a hash of options (type:,
  # required:, desc:, enum:). Declared, not introspected: `delegate` erases method signatures,
  # so the declaration is the schema.
  def self.exposing(method_name, tool_description, **param_specs)
    Class.new(self) do
      description tool_description
      param_specs.each do |param_name, spec|
        parameter param_name, **(spec.is_a?(Hash) ? spec : { desc: spec })
      end

      define_method(:execute) do |**arguments|
        guarding do
          engager.public_send(method_name, **absorb_null_arrays(only_allowed_values(arguments)))
        end
      end
    end
  end

  def initialize(engager = nil)
    @engager = engager
  end

  def engager
    @engager || raise(ArgumentError,
      "#{self.class.name} has no engager — build agent tools via the agent, " \
      "don't pass the tool class to with_tools")
  end

  def name
    self.class.name.demodulize.underscore.delete_suffix("_tool")
  end

  private
    def property_for(name, parameter)
      type = RubyLLM::Tool::SchemaDefinition.map_type(parameter.type)
      { "type" => type,
        "description" => parameter.description,
        "enum" => self.class.allowed_values[name],
        "items" => ({ "type" => "string" } if type == "array") }.compact
    end

    # Every tool answers the model with a serializable result, never an exception:
    # domain refusals and the library's own errors become { error: } payloads the
    # agent can reason about; genuine bugs still raise.
    def guarding
      yield.as_json
    rescue ArgumentError => error
      { error: error.message }
    rescue ActiveRecord::RecordInvalid => error
      { error: error.record.errors.full_messages }
    rescue ActiveRecord::RecordNotFound
      { error: "No record with that id is visible to this user" }
    rescue Fusion::Agent::Error => error
      { error: error.message }
    end

    # A declared enum is a promise only the schema holds the model to. #parameters_schema
    # tells it which values exist; nothing stops it sending another, and the domain
    # would then be called with a value nobody wrote down. Check here, so a param that
    # names a class is resolved from the declaration rather than from what arrived.
    # Refusal reaches the model as an { error: } payload (see #guarding), which is a
    # value it can act on — it picked from a list, so it can pick again.
    def only_allowed_values(arguments)
      arguments.each do |name, value|
        allowed = self.class.allowed_values[name]
        next if allowed.blank?
        Array(value).each do |sent|
          next if allowed.include?(sent.to_s)
          raise ArgumentError,
            "#{name} must be one of: #{allowed.join(", ")}. #{sent.inspect} is not."
        end
      end
      arguments
    end

    # The LLM can send an explicit null for an array param, which would bypass the
    # method's keyword default — the tool absorbs that fallibility so the domain
    # never sees it. Absent params stay absent, so keyword defaults still apply.
    def absorb_null_arrays(arguments)
      declared_parameters.each_value do |parameter|
        next unless parameter.type.to_s == "array" && arguments.key?(parameter.name)
        arguments[parameter.name] = Array(arguments[parameter.name])
      end
      arguments
    end
end
