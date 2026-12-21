import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { url: String, min: { type: Number, default: 3 } }
  static targets = ["frame", "table", "spinner", "cards", "error", "tableButton", "cardsButton"]

  // A request the browser can't send, as when the network is down, gets no response
  // to replace the rows, so the rows on screen are shown again, with a message.
  frameTargetConnected(frame) {
    frame.addEventListener("turbo:fetch-request-error", this.fetchFailed)
  }

  frameTargetDisconnected(frame) {
    frame.removeEventListener("turbo:fetch-request-error", this.fetchFailed)
  }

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
    const sourceUrl = new URL(this.#currentUrl(), window.location.origin)
    const search = this.#searchOn(sourceUrl, { enforceQueryMinimum })
    if (search === null) return

    // The frame keeps the address of a request that failed, so the search on screen
    // may be the one to send again.
    const url = this.#urlFor(search)
    if (url === sourceUrl.pathname + sourceUrl.search && !this.unfetched) return

    this.#search(url)
  }

  // The rows frame sends its links to the whole page, so Previous and Next are loaded
  // into it here. A click that opens a new tab or window is left to the browser.
  page(event) {
    const link = event.target.closest("a[href]")
    if (!link || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return

    event.preventDefault()
    // After a request that failed, the rows on screen and their Previous and Next may
    // be those of an earlier search than the one the box and the filters show. The
    // click then sends the search they show, not a page of the earlier one.
    const linked = new URL(link.href)
    const search = this.unfetched ? this.#searchOn(linked) : null
    linked.searchParams.delete("page")
    if (search !== null && search !== linked.searchParams.toString()) this.#search(this.#urlFor(search))
    else this.#load(link.href)
  }

  // An event from a frame inside the rows, such as one an app's own card loads, also
  // arrives here, and is not a failure of the rows. Turbo sends a request of its own
  // when it restores a page whose last request failed, as on Back, and that failure
  // arrives here too.
  fetchFailed = (event) => {
    if (event.target !== this.frameTarget) return

    this.unfetched = true
    if (this.hasSpinnerTarget) this.spinnerTarget.classList.add("hidden")
    if (this.hasErrorTarget) this.errorTarget.classList.remove("hidden")
    if (this.hasCardsTarget && localStorage.getItem("auto:view") === "cards") this.#activateCards()
    else this.#activateTable()
  }

  // The query string of the search the box and the filters show, on the other
  // parameters of an address. It is null while the box holds too few letters to search.
  #searchOn(address, { enforceQueryMinimum = true } = {}) {
    const input = this.element.querySelector("input[name=q]")
    const query = input ? input.value.trim() : ""
    if (enforceQueryMinimum && query.length > 0 && query.length < this.minValue) return null

    const params = new URLSearchParams(address.search)
    if (input) {
      if (query.length === 0) params.delete("q")
      else params.set("q", query)
    }
    this.element.querySelectorAll("select[name]").forEach((select) => {
      if (select.value === "") params.delete(select.name)
      else params.set(select.name, select.value)
    })
    params.delete("page")
    return params.toString()
  }

  #urlFor(search) {
    return this.urlValue + (search ? `?${search}` : "")
  }

  #search(url) {
    if (this.hasTableTarget) this.tableTarget.classList.add("hidden")
    if (this.hasCardsTarget) this.cardsTarget.classList.add("hidden")
    if (this.hasSpinnerTarget) this.spinnerTarget.classList.remove("hidden")

    this.#load(url)
  }

  #load(url) {
    this.unfetched = false
    if (this.hasErrorTarget) this.errorTarget.classList.add("hidden")
    this.frameTarget.src = url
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
