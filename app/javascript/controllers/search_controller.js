import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

export default class extends Controller {
  static values = { url: String, min: { type: Number, default: 3 } }
  static targets = ["table", "spinner", "cards", "tableButton", "cardsButton"]

  connect() {
    this.timeout = null
    if (localStorage.getItem("auto:view") === "cards") this.#activateCards()

    const frame = this.element.closest("turbo-frame")
    const wantsFocus = frame
      ? frame.dataset.focusSearch === "true"
      : sessionStorage.getItem("auto:focusSearch") === "true"
    if (frame && wantsFocus) delete frame.dataset.focusSearch
    if (!frame && wantsFocus) sessionStorage.removeItem("auto:focusSearch")
    if (wantsFocus) requestAnimationFrame(() => this.#focusInput())
  }

  input() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.submit(), 300)
  }

  blur() {
    clearTimeout(this.timeout)
    this.submit()
  }

  change() {
    clearTimeout(this.timeout)
    this.submit({ enforceQueryMinimum: false })
  }

  showTable() {
    localStorage.setItem("auto:view", "table")
    this.#activateTable()
  }

  showCards() {
    localStorage.setItem("auto:view", "cards")
    this.#activateCards()
  }

  submit({ enforceQueryMinimum = true } = {}) {
    const input = this.element.querySelector("input[name=q]")
    const query = input ? input.value.trim() : ""
    if (enforceQueryMinimum && query.length > 0 && query.length < this.minValue) return

    const frame = this.element.closest("turbo-frame")
    const sourceUrl = frame?.src
      ? new URL(frame.src, window.location.origin)
      : new URL(window.location.href)
    const params = new URLSearchParams(sourceUrl.search)
    if (input) {
      if (query.length === 0) params.delete("q")
      else params.set("q", query)
    }
    this.element.querySelectorAll("select[name]").forEach((select) => {
      if (select.value === "") params.delete(select.name)
      else params.set(select.name, select.value)
    })
    params.delete("page")

    const qs = params.toString()
    const url = this.urlValue + (qs ? `?${qs}` : "")

    const currentUrl = frame?.src
      ? this.#pathAndQuery(frame.src)
      : window.location.pathname + window.location.search
    if (url === currentUrl) return

    if (this.hasTableTarget) this.tableTarget.classList.add("hidden")
    if (this.hasCardsTarget) this.cardsTarget.classList.add("hidden")
    if (this.hasSpinnerTarget) this.spinnerTarget.classList.remove("hidden")

    if (frame) {
      frame.dataset.focusSearch = "true"
      frame.src = url
    } else {
      sessionStorage.setItem("auto:focusSearch", "true")
      requestAnimationFrame(() => Turbo.visit(url))
    }
  }

  #pathAndQuery(href) {
    const u = new URL(href, window.location.origin)
    return u.pathname + u.search
  }

  #focusInput() {
    const input = this.element.querySelector("input[name=q]")
    if (!input) return
    input.focus()
    const len = input.value.length
    input.setSelectionRange(len, len)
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
