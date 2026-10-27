require_relative "../application_system_test_case"

class CopyingAnInvitationLinkTest < ApplicationSystemTestCase
  test "copying the link puts it on the clipboard and says so" do
    invitation = user_invitations(:pending)
    sign_in_as :admin
    visit user_invitation_url(invitation)
    allow_clipboard_access

    click_on "Copy link"

    assert_selector "button", text: "Copied"
    assert_equal user_invitation_acceptance_url(invitation.token), clipboard_contents
    assert_selector "button", text: "Copy link", wait: 5
  end

  private
    # A person's click gets the clipboard; a Playwright context starts with no
    # permissions, so the write is refused unless they are granted.
    def allow_clipboard_access
      page.driver.with_playwright_page do |pw|
        pw.context.grant_permissions([ "clipboard-read", "clipboard-write" ])
      end
    end

    # Reading the clipboard is the only proof the copy landed: the label would change
    # just the same if writeText had failed.
    def clipboard_contents
      page.driver.with_playwright_page { |pw| pw.evaluate("navigator.clipboard.readText()") }
    end
end
