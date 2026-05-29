import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["btn", "panel"]

  connect() {
    const tab = new URLSearchParams(window.location.search).get("tab") || window.location.hash.slice(1)
    if (tab) {
      const panel = this.panelTargets.find(p => p.id === `tab-${tab}`)
      if (panel) {
        const index = this.panelTargets.indexOf(panel)
        this.select(index)
        return
      }
    }
    this.select(0)
  }

  switch(event) {
    this.activate(this.btnTargets.indexOf(event.currentTarget))
  }

  prev(event) {
    event.preventDefault()
    this.move(-1)
  }

  next(event) {
    event.preventDefault()
    this.move(1)
  }

  move(delta) {
    const focused = this.btnTargets.indexOf(document.activeElement)
    const from = focused === -1 ? this.currentIndex : focused
    const count = this.btnTargets.length
    const index = ((from + delta) % count + count) % count
    this.activate(index)
    this.btnTargets[index].focus()
  }

  activate(index) {
    this.select(index)
    const panelId = this.panelTargets[index]?.id?.replace("tab-", "")
    if (panelId) {
      history.replaceState(null, "", `#${panelId}`)
    }
  }

  select(index) {
    this.currentIndex = index
    this.btnTargets.forEach((btn, i) => {
      const active = i === index
      btn.tabIndex = active ? 0 : -1
      btn.setAttribute("aria-selected", active ? "true" : "false")
      if (active) {
        btn.classList.add("border-base-content", "text-base-content")
        btn.classList.remove("border-transparent", "text-base-content/60")
      } else {
        btn.classList.remove("border-base-content", "text-base-content")
        btn.classList.add("border-transparent", "text-base-content/60")
      }
    })
    this.panelTargets.forEach((panel, i) => {
      panel.classList.toggle("hidden", i !== index)
    })
    const activePanel = this.panelTargets[index]
    if (activePanel) {
      activePanel.querySelectorAll('turbo-frame[loading="lazy"]').forEach(frame => {
        frame.loading = "eager"
      })
    }
  }
}
