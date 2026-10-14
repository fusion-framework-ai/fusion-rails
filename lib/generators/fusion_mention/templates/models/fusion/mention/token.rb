# A mention token in message text. Two forms:
#
#   @[Person:1f0a…-… Jack Barlow]   names a record — type, id, and a display label
#   @[people?q=jack]                names a search — a collection and the query
#
# The label is space-separated, not pipe-separated: tokens must survive markdown
# table cells, and a pipe is a cell delimiter there.
#
# The agent writes tokens (its find tools hand it ids); rendering turns them into
# links (MentionsHelper). Resolution is restricted to auto-controller-registered
# models and follows each model's own declared posture — policy-scoped where it
# declares visible_to, open where the app declares nothing (the same rule the
# tool-scope convention states) — so a fabricated, invisible, deleted or malformed
# id degrades to the label as plain text, and a token can never become a working
# link to a record its reader may not reach. The label travels in the token
# precisely for that degraded case: a record that has since been deleted still
# reads as its name.
#
# Tokens are rendering only — deliberately not recorded. An AI naming a record in
# prose isn't a mention in the intentional sense (a search for Jack "mentions" every
# Jack), and actioned changes are already recorded by the domain itself. This grammar
# is the ready seam for real mentions when human-authored content (comment @mentions)
# arrives: content keeps its tokens, so a mention record can backfill from day one.
class Fusion::Mention::Token
  UUID = /\h{8}-\h{4}-\h{4}-\h{4}-\h{12}/

  # The id is matched loosely, not as a UUID: a token whose id is malformed rather than
  # merely wrong must still parse, so that it degrades to its label like any other
  # unresolvable token instead of leaking raw markup onto the page. Resolution needs no
  # guard for it — Postgres uuid columns cast a non-uuid to nil, so the lookup finds
  # nothing. UUID stays the shape reference() writes.
  RECORD = /@\[(?<type>[A-Z][A-Za-z:]*):(?<id>[^\s\]]+)(?: (?<label>[^\]]*))?\]/
  SEARCH = /@\[(?<collection>[a-z_]+)\?q=(?<query>[^\]]*)\]/

  attr_reader :type, :id, :label

  def self.scan(text)
    text.to_s.scan(RECORD).map { |type, id, label| new(type: type, id: id, label: label) }
  end

  # The one place the grammar is written, as well as read — everything that
  # composes a token goes through here. The label defaults to however the rest of
  # the app names that record, so a caller only passes one when it has a better
  # phrase than the record's own name.
  #
  # A closing bracket in the label would end the token early, and a backslash escape
  # would not survive markdown, which reads "\]" as "]". Square brackets become round
  # ones instead, so "Q3 [draft] plan" still reads as it should.
  def self.reference(record, label = default_label_for(record))
    "@[#{record.class.name}:#{record.id} #{label.to_s.tr("[]", "()")}]"
  end

  # Which attribute holds a record's name is the auto-controller's decision, made once
  # for the whole app — the tables, the cards and the created-record marker all read it
  # from here, so a token names a record the same way every other surface does.
  def self.default_label_for(record)
    record.public_send(Auto::ModelIntrospection.display_method(record.class))
  end
  private_class_method :default_label_for

  def initialize(type:, id:, label: nil)
    @type, @id, @label = type, id, label
  end

  def resolve(visible_to:)
    return unless model && visible_to
    reachable = model.respond_to?(:for_user) ? model.for_user(visible_to) : model.all
    reachable.find_by(id: id)
  end

  private
    # Linkable means: a real model, managed by a top-level auto-controller that
    # offers its show page. Scoping follows the model's own declaration — see
    # resolve.
    def model
      klass = type.safe_constantize
      return unless klass.is_a?(Class) && klass < ApplicationRecord
      klass if AutoController.controller_for_model(klass)&.offered_actions&.include?(:show)
    end
end
