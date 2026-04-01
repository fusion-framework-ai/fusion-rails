import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["passwordPanel", "passwordBtn", "codePanel", "codeBtn"]

  closeAll(event) {
    if (document.activeElement.tagName === "INPUT") return
    this.passwordPanelTarget.classList.add("hidden")
    this.passwordBtnTarget.classList.remove("hidden")
    this.codePanelTarget.classList.add("hidden")
    this.codeBtnTargets.forEach(btn => btn.classList.remove("hidden"))
  }

  showPassword() {
    this.codePanelTarget.classList.add("hidden")
    this.codeBtnTargets.forEach(btn => btn.classList.remove("hidden"))
    this.showPanel(this.passwordPanelTarget)
    this.passwordBtnTarget.classList.add("hidden")
  }

  showCode() {
    this.passwordPanelTarget.classList.add("hidden")
    this.passwordBtnTarget.classList.remove("hidden")
    this.showPanel(this.codePanelTarget)
    this.codeBtnTargets.forEach(btn => btn.classList.add("hidden"))
  }

  showPanel(panel) {
    panel.classList.remove("hidden", "animate-fade-in-down")
    panel.offsetHeight // force reflow so animation restarts if panel is reshown
    panel.classList.add("animate-fade-in-down")
    panel.querySelector("input:not([type=hidden])")?.focus()
  }
}
