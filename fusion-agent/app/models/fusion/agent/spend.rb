# RubyLLM's usage rows for a set of engagements: one row per provider attempt,
# priced when it ran, failed attempts included. Summed in the database. The rows
# belong to their engagement and are deleted with it.
class Fusion::Agent::Spend
  TOKEN_COLUMNS = %i[ input_tokens output_tokens cache_read_tokens cache_write_tokens thinking_tokens ].freeze
  COST_COLUMNS = %i[ input_cost output_cost cache_read_cost cache_write_cost thinking_cost total_cost ].freeze

  def self.of(engagements) = new(engagements)

  def initialize(engagements)
    @engagements = engagements
  end

  def usages
    RubyLLM::ActiveRecord::Usage.where(chat_type: Fusion::Agent::Engagement.polymorphic_name,
      chat_id: @engagements.unscope(:order).select(:id))
  end

  def tokens
    RubyLLM::Tokens.new(**TOKEN_COLUMNS.to_h { |column| [ column.to_s.delete_suffix("_tokens").to_sym, sums[column] ] })
  end

  # The total is nil while any attempt spent tokens without a price, rather than a
  # sum that leaves those out. An attempt that spent nothing costs nothing.
  def cost
    return RubyLLM::Cost.new(tokens: tokens) if unpriced.positive?

    RubyLLM::Cost.from_h(COST_COLUMNS.to_h { |column| [ column.to_s.delete_suffix("_cost").to_sym, sums[column] ] },
      tokens: tokens)
  end

  def total_tokens = tokens.to_h.values.compact.sum

  # Attempts that spent tokens but have no price.
  def unpriced = sums[:unpriced].to_i

  private
    # SQLite sums the decimal cost columns as floats; Postgres and MySQL keep them.
    def sums
      @sums ||= begin
        selects = (TOKEN_COLUMNS + COST_COLUMNS).map { |column| Arel.sql("SUM(#{column})") }
        selects << Arel.sql("SUM(CASE WHEN total_cost IS NULL " \
          "AND COALESCE(input_tokens, 0) + COALESCE(output_tokens, 0) > 0 THEN 1 ELSE 0 END)")
        row = (TOKEN_COLUMNS + COST_COLUMNS + [ :unpriced ]).zip(usages.pick(*selects)).to_h
        COST_COLUMNS.each { |column| row[column] = BigDecimal(row[column].to_s) unless row[column].nil? || row[column].is_a?(BigDecimal) }
        row
      end
    end
end
