# Every user, deactivated ones too, with their role: an admin's page. User's policy
# shows members only active users, so this controller checks for an admin itself
# and reads users with its own query. Destroying a user here deactivates them.
class Admin::UsersController < ApplicationController
  include AutoController::AutoViewable

  has_auto_views model: User, name: "User", only: %i[ index show ],
    key_attributes: %i[ name email_address role deactivated_at ],
    permit: %i[ first_name last_name email_address role deactivated_at ], sidebar: false

  before_action { head :forbidden unless Current.user&.admin? }
  before_action :set_user, only: %i[ show destroy ]

  def index
    users = AutoController.search_in_scope(User, User.order(:email_address), params[:q])
    @users = AutoController.filter_in_scope(User, users, params)
  end

  def show
  end

  def destroy
    if @user == Current.user
      redirect_to admin_user_path(@user), alert: "You can't deactivate yourself."
    else
      @user.deactivate
      redirect_to admin_user_path(@user), notice: "#{@user.email_address} is deactivated."
    end
  end

  private
    def set_user
      @user = User.find(params[:id])
    end
end
