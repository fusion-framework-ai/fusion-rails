import { Controller } from "@hotwired/stimulus"

// Keeps the conversation scrolled to the latest message, submits on Enter (Shift+Enter
// for a newline), and clears the composer after sending. Broadcasts morph the pane in
// place — the messages target never reconnects — so a MutationObserver re-pins the
// scroll when messages arrive, but only while the reader is already at the bottom:
// scrolling up to reread must never be yanked away.
export default class extends Controller {
  static targets = ["messages", "input", "form", "conclusion", "failure", "send", "reply", "streamedReply", "streamedText"]
  // Whether concluding closes the composer. A questionnaire that concludes is finished,
  // so its form goes. A document's interview is a
  // declaration, not a lock (Fusion::Agent::Engagement#concluded?): the manager reads the whole
  // draft for the first time at exactly that moment, and finding one wrong number
  // should not cost them a new interview.
  static values = { locksOnConclusion: { type: Boolean, default: true } }

  messagesTargetConnected() {
    this.shouldScrollToLastMessage = true
    this.scrollToBottom()
    this.messagesObserver = new MutationObserver(() => {
      if (this.shouldScrollToLastMessage) this.scrollToBottom()
    })
    this.messagesObserver.observe(this.messagesTarget, { childList: true, subtree: true, characterData: true })
  }

  messagesTargetDisconnected() {
    this.messagesObserver?.disconnect()
  }

  // The composer lives outside the morphed pane, so hide it when the conclusion
  // notice arrives via broadcast (a fresh render omits the form server-side).
  conclusionTargetConnected() {
    if (this.locksOnConclusionValue && this.hasFormTarget) this.formTarget.hidden = true
  }

  // Same reason as the conclusion notice: the composer sits outside the morphed pane, so
  // a failure arriving by broadcast has to reach it from here. Typing a second message on
  // top of an unanswered one only buries the first, so while a turn is broken the way on
  // is Try again — and when the retry lands a reply the block goes, this fires in
  // reverse, and the composer comes back without a reload.
  failureTargetConnected() {
    this.setComposerDisabled(true)
    this.clearStreamedReply()
  }

  failureTargetDisconnected() {
    this.setComposerDisabled(false)
  }

  // The pane morphs around the streamed reply and never empties it, so the saved reply
  // arriving is what takes it away, in the same frame.
  replyTargetConnected() {
    this.clearSavedStreamedReply()
  }

  // Text sent just before the reply was saved can arrive after the reply does.
  streamedTextTargetConnected() {
    this.clearSavedStreamedReply()
  }

  clearSavedStreamedReply() {
    const saved = this.streamedTextTargets.some(text => this.replyTargets.some(reply => reply.id === text.dataset.message))
    if (saved) this.clearStreamedReply()
  }

  clearStreamedReply() {
    if (this.hasStreamedReplyTarget) this.streamedReplyTarget.replaceChildren()
  }

  setComposerDisabled(disabled) {
    if (this.hasInputTarget) this.inputTarget.disabled = disabled
    if (this.hasSendTarget) this.sendTarget.disabled = disabled
  }

  trackScroll() {
    const messages = this.messagesTarget
    this.shouldScrollToLastMessage = messages.scrollTop + messages.clientHeight >= messages.scrollHeight - 48
  }

  submitOnEnter(event) {
    if (event.shiftKey) return
    event.preventDefault()
    if (this.inputTarget.value.trim()) this.formTarget.requestSubmit()
  }

  clear() {
    this.inputTarget.value = ""
    this.inputTarget.focus()
    this.shouldScrollToLastMessage = true
    requestAnimationFrame(() => this.scrollToBottom())
  }

  scrollToBottom() {
    if (this.hasMessagesTarget) this.messagesTarget.scrollTop = this.messagesTarget.scrollHeight
  }
}
