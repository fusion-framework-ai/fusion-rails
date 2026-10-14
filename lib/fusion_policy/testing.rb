# frozen_string_literal: true

module FusionPolicy
  # Test helper asserting the ruby and sql sides of visible_to agree: the scope
  # for_user and the predicate visible_to?. REQUIRED for a visible_to rule using
  # the explicit ruby/sql escape hatch (whose two sides make a claim of
  # equivalence); harmless for symbol-only rules. No other verb has a scope, so
  # any other verb is refused rather than compared with the visible_to scope.
  #
  #   include FusionPolicy::Testing
  #   assert_policy_consistent(Post, :visible_to, users: User.all, records: Post.all)
  module Testing
    def assert_policy_consistent(model, verb = :visible_to, users:, records:)
      unless verb.to_sym == :visible_to
        raise ArgumentError, "assert_policy_consistent compares the scope for_user with visible_to?, " \
                             "and #{verb} has no scope to compare; only :visible_to can be checked"
      end

      users.each do |user|
        from_scope = model.for_user(user).pluck(:id).sort
        from_ruby = records.select { |record| record.visible_to?(user) }.map(&:id).sort

        assert_equal from_ruby, from_scope,
                     "Policy visible_to on #{model} is inconsistent for #{user.inspect}: " \
                     "for_user=#{from_scope.inspect} but visible_to?=#{from_ruby.inspect}"
      end
    end
  end
end
