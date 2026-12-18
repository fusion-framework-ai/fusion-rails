import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { url: String, min: { type: Number, default: 3 } }
  static targets = ["frame", "table", "spinner", "cards", "tableButton", "cardsButton"]

  // The rows a search or a page returns are drawn in Table view, because the server
  // cannot see the choice, so Card view is put back on them. This also runs when the
  // page is first drawn, and when Turbo shows its saved copy of it.
  cardsTargetConnected() {
    if (localStorage.getItem("auto:view") === "cards") this.#activateCards()
  }

  input() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.submit(), 300)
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

    const sourceUrl = new URL(this.#currentUrl(), window.location.origin)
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
    if (url === sourceUrl.pathname + sourceUrl.search) return

    if (this.hasTableTarget) this.tableTarget.classList.add("hidden")
    if (this.hasCardsTarget) this.cardsTarget.classList.add("hidden")
    if (this.hasSpinnerTarget) this.spinnerTarget.classList.remove("hidden")

    this.frameTarget.src = url
  }

  // The rows frame sends its links to the whole page, so Previous and Next are loaded
  // into it here. A click that opens a new tab or window is left to the browser.
  page(event) {
    const link = event.target.closest("a[href]")
    if (!link || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return

    event.preventDefault()
    this.frameTarget.src = link.href
  }

  // The address the rows on screen came from. Before the first search or page the rows
  // frame has none of its own: a tab's rows came with the nested index the tab loaded,
  // and an index's with the page.
  #currentUrl() {
    return this.frameTarget.src || this.element.closest("turbo-frame")?.src || window.location.href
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
