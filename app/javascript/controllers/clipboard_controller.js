import { Controller } from "@hotwired/stimulus"

// Copies its text value to the clipboard, and says so on the button for two seconds.
export default class extends Controller {
  static values = { text: String }

  disconnect() {
    clearTimeout(this.restoreTimeout)
  }

  async copy() {
    await navigator.clipboard.writeText(this.textValue)
    this.confirm()
  }

  // The button wraps an icon as well as its label, so only the trailing text node
  // is ours to swap: textContent would take the icon with it.
  confirm() {
    const label = this.element.lastChild
    this.original ||= label.textContent

    label.textContent = "Copied"
    clearTimeout(this.restoreTimeout)
    this.restoreTimeout = setTimeout(() => label.textContent = this.original, 2000)
  }
}
