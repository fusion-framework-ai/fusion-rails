import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dialog", "frame", "select", "typeahead"]
  static values = { url: String }

  open() {
    this.frameTarget.src = this.urlValue
    this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }

  dialogClosed() {
    this.frameTarget.removeAttribute("src")
    this.frameTarget.innerHTML = ""
  }

  // The created record becomes the field's choice: an option on a select, or the
  // typeahead's id, type and name.
  handleFrameLoad() {
    const success = this.frameTarget.querySelector("[data-created-id]")
    if (!success) return

    const { createdId, createdType, createdDisplay } = success.dataset
    if (this.hasSelectTarget) {
      this.selectTarget.add(new Option(createdDisplay, createdId, true, true))
      this.selectTarget.value = createdId
    } else if (this.hasTypeaheadTarget) {
      this.typeaheadTarget.dispatchEvent(new CustomEvent("nested-new:created", { detail: { id: createdId, type: createdType, name: createdDisplay } }))
    }
    this.close()
  }
}
