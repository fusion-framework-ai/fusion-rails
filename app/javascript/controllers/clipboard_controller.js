import { Controller } from "@hotwired/stimulus"

// Copies its text value to the clipboard.
export default class extends Controller {
  static values = { text: String }

  copy() {
    navigator.clipboard.writeText(this.textValue)
  }
}
