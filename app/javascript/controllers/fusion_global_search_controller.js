import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["input", "dropdown", "hint", "item"]
  static values = { url: String }

  connect() {
    this.debounceTimer = null
    this.selectedIndex = -1

    this.boundDocClick = this.onDocClick.bind(this)
    this.boundGlobalKey = this.onGlobalKey.bind(this)
    this.boundFrameLoad = this.onFrameLoad.bind(this)

    document.addEventListener("click", this.boundDocClick)
    document.addEventListener("keydown", this.boundGlobalKey)
    this.frame.addEventListener("turbo:frame-load", this.boundFrameLoad)
  }

  disconnect() {
    clearTimeout(this.debounceTimer)
    document.removeEventListener("click", this.boundDocClick)
    document.removeEventListener("keydown", this.boundGlobalKey)
    this.frame.removeEventListener("turbo:frame-load", this.boundFrameLoad)
  }

  input() {
    if (this.hasHintTarget) this.hintTarget.classList.toggle("hidden", this.inputTarget.value.length > 0)
    clearTimeout(this.debounceTimer)
    this.debounceTimer = setTimeout(() => this.fetch(), 200)
  }

  keydown(event) {
    switch (event.key) {
      case "Escape":
        this.close()
        this.inputTarget.blur()
        return
      case "ArrowDown":
        event.preventDefault()
        this.highlight(this.selectedIndex + 1)
        return
      case "ArrowUp":
        event.preventDefault()
        this.highlight(this.selectedIndex - 1)
        return
      case "Enter":
        if (this.selectedIndex >= 0) {
          const target = this.itemTargets[this.selectedIndex]
          if (target) {
            event.preventDefault()
            target.click()
          }
        }
    }
  }

  fetch() {
    const query = this.inputTarget.value.trim()
    if (query.length < 2) {
      this.close()
      return
    }
    this.frame.src = `${this.urlValue}?q=${encodeURIComponent(query)}`
    this.open()
  }

  open() {
    this.dropdownTarget.classList.remove("hidden")
  }

  close() {
    this.dropdownTarget.classList.add("hidden")
    this.selectedIndex = -1
  }

  onFrameLoad() {
    this.selectedIndex = -1
    this.itemTargets.forEach((el) => el.removeAttribute("aria-selected"))
  }

  onDocClick(event) {
    if (!this.element.contains(event.target)) this.close()
  }

  onGlobalKey(event) {
    if (
      event.key === "/" &&
      document.activeElement !== this.inputTarget &&
      !/^(INPUT|TEXTAREA|SELECT)$/.test(document.activeElement.tagName) &&
      !document.activeElement.isContentEditable
    ) {
      event.preventDefault()
      this.inputTarget.focus()
      this.inputTarget.select()
    }
  }

  highlight(index) {
    const items = this.itemTargets
    if (items.length === 0) {
      this.selectedIndex = -1
      return
    }
    this.selectedIndex = ((index % items.length) + items.length) % items.length
    items.forEach((el, i) => {
      if (i === this.selectedIndex) {
        el.setAttribute("aria-selected", "true")
        el.scrollIntoView({ block: "nearest" })
      } else {
        el.removeAttribute("aria-selected")
      }
    })
  }

  get frame() {
    return this.dropdownTarget.querySelector("turbo-frame")
  }
}
