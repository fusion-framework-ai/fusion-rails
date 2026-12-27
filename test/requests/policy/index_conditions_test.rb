# frozen_string_literal: true

require "dummy_helper"

# An index shows the records that meet every condition at once: the parent in its URL,
# its controller's scope: and the policy. A policy that filters by a column the page
# filters by too narrows that condition, and never replaces it.
class PolicyIndexConditionsTest < ActionDispatch::IntegrationTest
  setup do
    @user = sign_up
    post session_path, params: { email_address: @user.email_address, password: "a-long-enough-password" }

    @apple = organization_reached_by(@user, "Apple Corps")
    @emi = organization_reached_by(@user, "EMI")
    @decca = Organization.create!(name: "Decca")

    @apple.contracts.create!(name: "Abbey Road", status: :signed)
    @apple.contracts.create!(name: "Get Back", status: :draft)
    @emi.contracts.create!(name: "Revolver", status: :signed)
    @decca.contracts.create!(name: "Audition", status: :signed)
  end

  test "a nested index keeps to its parent when the user may see another parent's records" do
    get organization_contracts_path(@apple)

    assert_response :ok
    assert_shows "Abbey Road", "Get Back"
    assert_hides "Revolver", "Audition"
  end

  test "so does its JSON" do
    get organization_contracts_path(@apple, format: :json), headers: bearer(@user)

    assert_equal [ "Abbey Road", "Get Back" ], response.parsed_body.pluck("name").sort
  end

  test "a nested index still hides the records the policy hides" do
    get organization_contracts_path(@decca)

    assert_response :ok
    assert_hides "Audition"
  end

  test "an index keeps to its controller's scope:" do
    get contracts_path

    assert_response :ok
    assert_shows "Abbey Road", "Revolver"
    assert_hides "Get Back", "Audition"
  end

  test "the records a user may see are the ones both the relation and the policy hold" do
    visible = AutoController::Authorizable.visible(@apple.contracts.status_signed, Contract, @user)

    assert_equal [ "Abbey Road" ], visible.pluck(:name)
  end

  test "a policy that opens the whole model adds nothing to the query" do
    payments = @apple.payments

    assert_equal payments.to_sql, AutoController::Authorizable.visible(payments, Payment, @user).to_sql
  end

  test "nor does one of several checks that opens it" do
    assert_adds_nothing(contracts_shown_by { where(id: 0).or(all) })
  end

  test "nor does an order, which a policy has no use for" do
    assert_adds_nothing(contracts_shown_by { order(:name) })
  end

  # PostgreSQL refuses to order a subquery of distinct ids by another column.
  test "a policy's order is left out of the query" do
    model = contracts_shown_by { where.not(name: "Get Back").distinct.order(:name) }

    assert_not_includes AutoController::Authorizable.visible(model.all, model, @user).to_sql, "ORDER BY"
  end

  test "a policy that selects columns narrows by the records it returns" do
    assert_equal [ "Get Back" ], names_shown(contracts_shown_by { where(name: "Get Back").select("contracts.*") })
    assert_equal [ "Get Back" ], names_shown(contracts_shown_by { where(name: "Get Back").select(:organization_id) })
  end

  test "a policy that narrows by something other than a condition still narrows" do
    assert_equal [ "Abbey Road", "Get Back", "Revolver" ], names_shown(contracts_shown_by { joins(organization: :people) })
    assert_equal [ "Abbey Road" ], names_shown(contracts_shown_by { order(:name).limit(1) })
    assert_empty names_shown(contracts_shown_by { limit(0) })
  end

  test "a model without one primary key keeps to both conditions" do
    @emi.contracts.create!(name: "Get Back")

    [ nil, %w[ organization_id name ] ].each do |primary_key|
      model = contracts_shown_by(primary_key:) { where(name: "Get Back").order(:name) }
      on_page = model.where(organization_id: @apple.id).order(:status)
      assert_equal [ [ @apple.id, "Get Back" ] ], AutoController::Authorizable.visible(on_page, model, @user).pluck(:organization_id, :name)

      # Its records can't be matched by a key, so a policy that joins is refused, not guessed at.
      joining = contracts_shown_by(primary_key:) { joins(:organization) }
      assert_raises(ArgumentError) { AutoController::Authorizable.visible(joining.all, joining, @user) }
    end
  end

  test "a policy that returns another model's records raises, and shows none" do
    model = contracts_shown_by { Organization.all }

    error = assert_raises(FusionPolicy::Error) { AutoController::Authorizable.visible(model.all, model, @user) }
    assert_match "Organization", error.message
  end

  private
    def organization_reached_by(user, name)
      Organization.create!(name: name).tap { it.people.create!(first_name: "George", last_name: "Martin", owner: user) }
    end

    # Contracts under a policy of their own, whose sql: is the block.
    def contracts_shown_by(primary_key: "id", &policy)
      Class.new(Contract) do
        self.table_name = "contracts"
        self.primary_key = primary_key
        def self.name = "Contract"
        define_singleton_method(:for_user) { |_user| instance_exec(&policy) }
      end
    end

    def names_shown(model) = AutoController::Authorizable.visible(model.all, model, @user).pluck(:name).sort

    def assert_adds_nothing(model)
      assert_equal model.all.to_sql, AutoController::Authorizable.visible(model.all, model, @user).to_sql
    end

    def assert_shows(*names) = names.each { assert_includes response.body, it }
    def assert_hides(*names) = names.each { assert_not_includes response.body, it }
end
