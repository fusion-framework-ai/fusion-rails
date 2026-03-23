import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

export default class extends Controller {
  static values = { url: String, min: { type: Number, default: 3 } }
  static targets = ["table", "spinner"]

  connect() {
    this.timeout = null
  }

  input() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.submit(), 300)
  }

  blur() {
    clearTimeout(this.timeout)
    this.submit()
  }

  submit() {
    const query = this.element.querySelector("input[name=q]").value.trim()
    if (query.length > 0 && query.length < this.minValue) return

    const params = new URLSearchParams(window.location.search)
    if (query.length === 0) {
      params.delete("q")
    } else {
      params.set("q", query)
    }

    if (this.hasTableTarget) this.tableTarget.classList.add("hidden")
    if (this.hasSpinnerTarget) this.spinnerTarget.classList.remove("hidden")

    const qs = params.toString()
    const url = this.urlValue + (qs ? `?${qs}` : "")
    requestAnimationFrame(() => Turbo.visit(url))
  }
}
