require "dummy_helper"

# A nested create checks the policy against a copy of the record before it creates
# it. The copy must not join the parent's association, or a child that saves its
# parent, such as one that keeps a total on it, is saved twice.
class NestedCreateTest < ActionDispatch::IntegrationTest
  setup do
    @admin = sign_up("admin@example.com", role: :admin)
    sign_in @admin
    @product = Product.create!(organization: Organization.create!(name: "Apple Corps"), name: "Abbey Road", status: :active)
  end

  test "a child that saves its parent is created once" do
    assert_difference -> { @product.notes.count }, 1 do
      post product_notes_path(@product), params: { note: { name: "Take 1", owner_id: @admin.id } }
    end
  end

  private
    def sign_in(user)
      post session_path, params: { email_address: user.email_address, password: "a-long-enough-password" }
    end
end
