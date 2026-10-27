# What a user may do. Each role is a check a policy can name, `visible_to :member`,
# and holds the roles below it.
module User::Role
  extend ActiveSupport::Concern

  included do
    # prefix: avoids colliding with ActiveRecord's reserved `readonly?`.
    enum :role, { admin: "admin", member: "member", readonly: "readonly" }, default: :member, prefix: true
    role_hierarchy admin: %i[member], member: %i[readonly]
  end

  def admin? = role_admin?
end
