import { Controller } from "@hotwired/stimulus"

// Applies a theme and remembers it in localStorage["theme"], which the host app's
// layout head script reads back on the next page load.
//
// "system" is spelled by removing the key: currentTheme then falls back to the OS
// preference, which is the same fallback the head script makes. A page offering the
// choice as a set of buttons can declare each one an option target to have the
// current one marked.
export default class extends Controller {
  static targets = ["icon", "option"]

  connect() {
    this.applyTheme(this.currentTheme)
    this.#markChosen()
  }

  switch(event) {
    const choice = this.#choiceFor(event.currentTarget)

    if (choice === "system") {
      localStorage.removeItem("theme")
    } else {
      localStorage.setItem("theme", choice)
    }

    this.applyTheme(this.currentTheme)
    this.#markChosen()
  }

  applyTheme(theme) {
    document.documentElement.setAttribute("data-theme", theme)
  }

  get currentTheme() {
    return this.storedTheme ||
      (window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light")
  }

  get storedTheme() {
    return localStorage.getItem("theme")
  }

  // A Stimulus action param, because daisyUI reads data-theme itself to scope a theme
  // to an element — a button that spells its choice that way renders in it. The older
  // data-theme spelling still works.
  #choiceFor(element) {
    return element.dataset.themeChoiceParam || element.dataset.theme
  }

  #markChosen() {
    const chosen = this.storedTheme || "system"

    this.optionTargets.forEach(option => {
      const isChosen = this.#choiceFor(option) === chosen
      option.classList.toggle("btn-active", isChosen)
      option.setAttribute("aria-pressed", isChosen)
    })
  }
}
