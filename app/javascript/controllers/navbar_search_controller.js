import { Controller } from "@hotwired/stimulus"

// Slides in from the right on open and back out on close. Animated here rather than in a
// stylesheet because this gem ships CSS only as generator templates: a keyframe would
// reach new apps and never the installed ones, and close() waits for the animation to
// finish — one that never runs would leave the bar with no way to shut.
const SLIDE = [
  { opacity: 0, transform: "translateX(16px)" },
  { opacity: 1, transform: "none" }
]

// Global search is hidden below md rather than absent, so the magnifier reveals the input
// that is already on the page and already wired — there is no second search.
//
// Opening hides the rest of the bar rather than covering it. An overlay would leave the
// logo and the user menu underneath, still tabbable and still read aloud.
export default class extends Controller {
  static targets = ["panel"]

  open() {
    this.panelTarget.getAnimations().forEach((animation) => animation.cancel())
    this.element.setAttribute("data-searching", "")
    this.panelTarget.animate(SLIDE, this.timing(300, "ease-out"))
    this.panelTarget.querySelector("input").focus()
  }

  // The bar has to stay in the layout until the fade finishes, so the attribute comes off
  // after it rather than on the click. Reopening cancels the fade, which rejects here and
  // leaves the bar open. Above md there is nothing to close, and Escape reaches this from
  // the desktop search box.
  async close() {
    if (!this.element.hasAttribute("data-searching")) return

    const fade = this.panelTarget.animate(SLIDE, {
      ...this.timing(200, "ease-in"), direction: "reverse", fill: "forwards"
    })

    try {
      await fade.finished
    } catch {
      return
    }

    this.element.removeAttribute("data-searching")
    fade.cancel()
  }

  // Motion a reader asked not to see is collapsed rather than skipped, so close() still
  // has something to wait on.
  timing(duration, easing) {
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    return { duration: still ? 0 : duration, easing }
  }
}
