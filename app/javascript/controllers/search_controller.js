import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

export default class extends Controller {
  static values = { url: String, min: { type: Number, default: 3 } }
  static targets = ["table", "spinner", "cards", "tableButton", "cardsButton"]

  connect() {
    this.timeout = null
    if (localStorage.getItem("auto:view") === "cards") this.#activateCards()
  }

  input() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.submit(), 300)
  }

  blur() {
    clearTimeout(this.timeout)
    this.submit()
  }

  showTable() {
    localStorage.setItem("auto:view", "table")
    this.#activateTable()
  }

  showCards() {
    localStorage.setItem("auto:view", "cards")
    this.#activateCards()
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
    if (this.hasCardsTarget) this.cardsTarget.classList.add("hidden")
    if (this.hasSpinnerTarget) this.spinnerTarget.classList.remove("hidden")

    const qs = params.toString()
    const url = this.urlValue + (qs ? `?${qs}` : "")
    const frame = this.element.closest("turbo-frame")
    if (frame) {
      frame.src = url
    } else {
      requestAnimationFrame(() => Turbo.visit(url))
    }
  }

  #activateTable() {
    if (this.hasTableTarget) this.tableTarget.classList.remove("hidden")
    if (this.hasCardsTarget) this.cardsTarget.classList.add("hidden")
    if (this.hasTableButtonTarget) this.tableButtonTarget.classList.add("btn-active")
    if (this.hasCardsButtonTarget) this.cardsButtonTarget.classList.remove("btn-active")
  }

  #activateCards() {
    if (this.hasTableTarget) this.tableTarget.classList.add("hidden")
    if (this.hasCardsTarget) this.cardsTarget.classList.remove("hidden")
    if (this.hasTableButtonTarget) this.tableButtonTarget.classList.remove("btn-active")
    if (this.hasCardsButtonTarget) this.cardsButtonTarget.classList.add("btn-active")
  }
}
