import { Controller } from "@hotwired/stimulus"

// A belongs_to picked by searching. The list opens on focus with the first page
// and narrows as the person types. The choice lands in the hidden id, and in the
// hidden type for a polymorphic association. The server answers
// { groups: [ { type, label, more, records: [ { id, name } ] } ] }.
export default class extends Controller {
  static targets = ["input", "id", "type", "list", "clear"]
  static values = { url: String }

  connect() {
    this.chosenName = this.inputTarget.value
    this.timer = null
    this.request = null
    this.selectedIndex = -1
  }

  disconnect() {
    clearTimeout(this.timer)
    this.request?.abort()
  }

  open() {
    if (this.isOpen) return
    this.fetch()
  }

  // Typing unchooses: the text no longer names the record the id held, and there
  // is no chosen name to go back to on blur.
  input() {
    this.setChoice({ id: "", type: "" })
    this.chosenName = ""
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.fetch(), 200)
  }

  keydown(event) {
    switch (event.key) {
      case "ArrowDown":
        event.preventDefault()
        if (this.isOpen) this.highlight(this.selectedIndex + 1)
        else this.fetch()
        return
      case "ArrowUp":
        event.preventDefault()
        if (this.isOpen) this.highlight(this.selectedIndex - 1)
        return
      case "Enter":
        if (!this.isOpen) return
        event.preventDefault()
        if (this.options[this.selectedIndex]) this.choose(this.options[this.selectedIndex].dataset)
        return
      case "Escape":
        if (!this.isOpen) return
        event.preventDefault()
        this.close()
    }
  }

  // A click on an option would move focus out of the input before the click
  // lands, and focusout would close the list under it; mousedown chooses first.
  mousedown(event) {
    const option = event.target.closest("[role=option]")
    if (!option) {
      event.preventDefault()
      return
    }
    event.preventDefault()
    this.choose(option.dataset)
  }

  focusout(event) {
    if (this.element.contains(event.relatedTarget)) return
    this.close()
    // Text that names no chosen record goes back to the chosen name, or to nothing.
    this.inputTarget.value = this.chosenName
  }

  clear() {
    this.setChoice({ id: "", type: "", name: "" })
    this.inputTarget.focus()
    this.fetch()
  }

  // The record the New button's dialog has just created.
  created(event) {
    this.choose(event.detail)
  }

  choose({ id, type, name }) {
    this.setChoice({ id, type, name })
    this.close()
  }

  async fetch() {
    this.request?.abort()
    this.request = new AbortController()
    const url = new URL(this.urlValue, window.location.origin)
    const query = this.inputTarget.value.trim()
    if (query) url.searchParams.set("q", query)

    try {
      const response = await fetch(url, { headers: { Accept: "application/json" }, signal: this.request.signal })
      const groups = response.ok ? (await response.json()).groups : []
      this.render(groups)
    } catch (error) {
      if (error.name !== "AbortError") throw error
    }
  }

  render(groups) {
    const list = this.listTarget
    list.replaceChildren()
    let any = false
    // A polymorphic field names each class even when one remains, so the person
    // knows what they are choosing; one class is no news.
    for (const group of groups) {
      if (this.hasTypeTarget) list.appendChild(this.heading(group.label))
      for (const record of group.records) {
        any = true
        list.appendChild(this.option(record, group.type))
      }
      if (group.more) list.appendChild(this.note(`More ${group.label.toLowerCase()} match. Keep typing to narrow.`))
    }
    if (!any) list.appendChild(this.note("No results"))
    this.selectedIndex = -1
    list.classList.remove("hidden")
    this.inputTarget.setAttribute("aria-expanded", "true")
  }

  close() {
    this.listTarget.classList.add("hidden")
    this.listTarget.replaceChildren()
    this.selectedIndex = -1
    this.inputTarget.setAttribute("aria-expanded", "false")
  }

  highlight(index) {
    const options = this.options
    if (options.length === 0) return
    this.selectedIndex = ((index % options.length) + options.length) % options.length
    options.forEach((option, i) => {
      if (i === this.selectedIndex) {
        option.setAttribute("aria-selected", "true")
        option.scrollIntoView({ block: "nearest" })
      } else {
        option.removeAttribute("aria-selected")
      }
    })
  }

  setChoice({ id, type, name }) {
    this.idTarget.value = id ?? ""
    if (this.hasTypeTarget) this.typeTarget.value = type ?? ""
    if (name !== undefined) {
      this.inputTarget.value = name
      this.chosenName = name
    }
    this.clearTarget.classList.toggle("hidden", !this.idTarget.value)
  }

  heading(label) {
    const item = document.createElement("li")
    item.className = "menu-title"
    item.textContent = label
    return item
  }

  option(record, type) {
    const item = document.createElement("li")
    const link = document.createElement("a")
    link.setAttribute("role", "option")
    link.className = "aria-selected:bg-base-200"
    link.dataset.id = record.id
    link.dataset.type = type
    link.dataset.name = record.name
    link.textContent = record.name
    item.appendChild(link)
    return item
  }

  note(text) {
    const item = document.createElement("li")
    item.className = "menu-disabled"
    const span = document.createElement("span")
    span.className = "italic"
    span.textContent = text
    item.appendChild(span)
    return item
  }

  get options() {
    return Array.from(this.listTarget.querySelectorAll("[role=option]"))
  }

  get isOpen() {
    return !this.listTarget.classList.contains("hidden")
  }
}
