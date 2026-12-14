import { Controller } from "@hotwired/stimulus"

const CLOSED = "-translate-x-full"
const KEPT_OPEN = "auto:sidebarKeptOpen"

export default class extends Controller {
  static targets = ["sidebar"]

  // On the page a keepOpen link loaded. No slide: to the user the sidebar never closed.
  sidebarTargetConnected(sidebar) {
    if (sessionStorage.getItem(KEPT_OPEN) === "true") {
      sidebar.style.transition = "none"
      sidebar.classList.remove(CLOSED)
      requestAnimationFrame(() => sidebar.style.transition = "")

      // Turbo shows its cached copy of the page first, and the page itself must open too.
      if (!document.documentElement.hasAttribute("data-turbo-preview")) {
        sessionStorage.removeItem(KEPT_OPEN)
      }
    }
  }

  toggle() {
    this.sidebarTarget.classList.toggle(CLOSED)
  }

  close(event) {
    if (!this.sidebarTarget.contains(event.target)) {
      this.sidebarTarget.classList.add(CLOSED)
    }
  }

  // For a link that changes what the sidebar lists. A wide screen shows the sidebar
  // without opening it, so there the class stays and nothing is kept.
  keepOpen() {
    if (!this.sidebarTarget.classList.contains(CLOSED)) {
      sessionStorage.setItem(KEPT_OPEN, "true")
    }
  }
}
