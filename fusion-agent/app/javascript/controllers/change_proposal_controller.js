import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Gives the proposed form's own buttons their conversational meaning. Save: a
// successful submission renders a confirmation marker into the frame
// (auto/inline_created, auto/inline_updated), and the applied message posts as the
// user's words. Cancel: the form's own Cancel link has nowhere to navigate inside
// the chat, so its click posts the refusal instead. Either message resolves the
// proposal (liveness is positional) and the server broadcasts the card away. A
// validation error re-renders the form with no marker and no navigation — no
// message, still live.
//
// The words are the proposal's, not ours: we report which proposal spoke and, on a
// create, which record the marker says was made. The server turns that into the
// sentence, so a new record is named by the one place that writes mention tokens.
export default class extends Controller {
  static targets = [ "frame" ]
  static values = { messagesUrl: String, id: String }

  #spoken = false

  connect() {
    this.element.addEventListener("turbo:frame-load", this.#confirmationLoaded)
    this.element.addEventListener("click", this.#cancelClicked)
    this.#scrollIntoRegion()
  }

  // The proposals region scrolls once its forms outgrow it, and a form is appended
  // after the others, so one that arrives under a tall form is out of sight. Only the
  // region moves: scrollIntoView would also move the page under the reader.
  #scrollIntoRegion() {
    const region = this.element.parentElement
    region.scrollTop += this.element.getBoundingClientRect().top - region.getBoundingClientRect().top
  }

  // Only our own frame finishing counts. A proposed form contains forms of its own — a
  // belongs_to field's nested-new modal renders a turbo-frame inside it — and those loads
  // bubble up here carrying a created-record marker for a record the user didn't propose.
  // Reading one as our confirmation resolved the proposal and took the half-filled form
  // off the page with it. Identity is the fix: moving this listener onto the frame would
  // not help, because a nested frame's load bubbles through it just the same.
  #confirmationLoaded = (event) => {
    if (event.target !== this.frameTarget) return

    const marker = this.frameTarget.querySelector("[data-created-display], [data-updated-display]")
    // The form has loaded. The card was one line tall when it connected, so only now
    // can the region show the form itself. Only the newest form moves the region: on a
    // page with several waiting, their forms load in any order, and an older one that
    // loaded last would take the region back to itself.
    if (!marker) {
      if (this.element === this.element.parentElement.lastElementChild) this.#scrollIntoRegion()
      return
    }

    this.#resolve("applied", marker.dataset.createdId ?? "")
  }

  // The inline form's Cancel is the nested-new modal's close button — there is no
  // modal to close in the chat, so the click is ours; the full form's Cancel is a
  // link with nowhere to navigate inside the frame.
  //
  // Which means a nested-new modal's own Cancel and ✕ look identical to ours. They are
  // not: backing out of a nested form refuses nothing. Anything inside a dialog belongs
  // to that modal, and our own form is never in one.
  #cancelClicked = (event) => {
    const cancel = event.target.closest('button[data-action~="nested-new#close"], form a')
    if (!cancel || cancel.closest("dialog")) return

    event.preventDefault()
    this.#resolve("refused")
  }

  #resolve(outcome, createdId = "") {
    if (this.#spoken) return
    this.#spoken = true

    const body = new FormData()
    body.append("change_proposal_id", this.idValue)
    body.append("outcome", outcome)
    body.append("created_id", createdId)

    const headers = { "Accept": "text/vnd.turbo-stream.html" }
    const csrf = document.querySelector('meta[name="csrf-token"]')?.content
    if (csrf) headers["X-CSRF-Token"] = csrf

    fetch(this.messagesUrlValue, { method: "POST", headers, body })
      .then(response => response.text())
      .then(html => Turbo.renderStreamMessage(html))
  }
}
