# frozen_string_literal: true

module FusionPolicy
  # Test helper asserting the ruby and sql sides of a rule agree. REQUIRED for
  # any rule using the explicit ruby/sql escape hatch (whose two sides make a
  # claim of equivalence); harmless for symbol-only rules.
  #
  #   include FusionPolicy::Testing
  #   assert_policy_consistent(Post, :visible_to, users: User.all, records: Post.all)
  module Testing
    def assert_policy_consistent(model, verb = :visible_to, users:, records:)
      predicate = :"#{verb}?"

      users.each do |user|
        from_scope = model.for_user(user).pluck(:id).sort
        from_ruby  = records.select { |record| record.public_send(predicate, user) }.map(&:id).sort

        assert_equal from_ruby, from_scope,
                     "Policy #{verb} on #{model} is inconsistent for #{user.inspect}: " \
                     "for_user=#{from_scope.inspect} but #{predicate}=#{from_ruby.inspect}"
      end
    end
  end
end
