import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["digit", "code", "submit"]

  connect() {
    this.digitTargets[0]?.focus()
    this.syncCode()
  }

  onInput(event) {
    const input = event.target
    input.value = input.value.replace(/\D/g, "").slice(-1)

    if (input.value) {
      const next = this.digitTargets[this.digitTargets.indexOf(input) + 1]
      next?.focus()
    }

    this.syncCode()
  }

  onKeydown(event) {
    const input = event.target
    if (event.key === "Backspace" && !input.value) {
      const prev = this.digitTargets[this.digitTargets.indexOf(input) - 1]
      prev?.focus()
    }
  }

  onPaste(event) {
    event.preventDefault()
    const digits = (event.clipboardData || window.clipboardData)
      .getData("text")
      .replace(/\D/g, "")
      .slice(0, this.digitTargets.length)
      .split("")

    digits.forEach((digit, i) => this.digitTargets[i].value = digit)
    const focusIndex = Math.min(digits.length, this.digitTargets.length - 1)
    this.digitTargets[focusIndex]?.focus()

    this.syncCode()
  }

  syncCode() {
    const code = this.digitTargets.map(i => i.value).join("")
    this.codeTarget.value = code

    if (code.length === this.digitTargets.length) {
      this.submitTarget.removeAttribute("disabled")
      this.submitTarget.classList.remove("opacity-50", "cursor-not-allowed")
    } else {
      this.submitTarget.setAttribute("disabled", "disabled")
      this.submitTarget.classList.add("opacity-50", "cursor-not-allowed")
    }
  }
}
