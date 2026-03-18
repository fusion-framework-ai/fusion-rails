import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

export default class extends Controller {
  static values = { url: String }

  visit(event) {
    if (event.target.closest("a, button")) return
    Turbo.visit(this.urlValue)
  }
}
