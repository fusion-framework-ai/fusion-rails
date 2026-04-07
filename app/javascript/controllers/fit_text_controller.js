import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.fit()
    this._observer = new ResizeObserver(() => this.fit())
    this._observer.observe(this.element.parentElement)
  }

  disconnect() {
    this._observer?.disconnect()
  }

  fit() {
    const el = this.element
    el.style.fontSize = ""
    el.style.whiteSpace = "nowrap"

    const max = parseFloat(getComputedStyle(el).fontSize)
    let size = max

    while (el.scrollWidth > el.clientWidth && size > 10) {
      size -= 0.5
      el.style.fontSize = `${size}px`
    }
  }
}
