import { Controller } from "@hotwired/stimulus"

const FOCUSABLE = "input, textarea, select, button, a[href], summary"

// Dictates into the reply form while Space or the microphone button is held. The
// server's text arrives as an appended element, so it is read as a target connecting.
export default class extends Controller {
  static targets = ["input", "microphone", "form", "audio", "status", "spinner", "transcript", "failure"]

  // Shown only where it works: a browser cannot record on a page not served over
  // HTTPS, and nothing answers a press before this has loaded.
  connect() {
    this.microphoneTarget.classList.toggle("invisible", !this.canRecord)
  }

  // Ending the tracks stops the recorder, which then finds the form gone and uploads nothing.
  disconnect() {
    this.held = false
    this.stream?.getTracks().forEach(track => track.stop())
  }

  // In the reply form a tap of Space is a space, so only a held key dictates: the
  // browser repeats a held key, and the first repeat starts the recording.
  holdSpace(event) {
    if (!this.ready || event.isComposing || event.ctrlKey || event.metaKey || event.altKey) return

    if (event.target === this.inputTarget) {
      if (event.repeat) {
        event.preventDefault()
        // Once for each press: a refused microphone must not start again on every repeat.
        if (!this.spaceHeld) {
          this.spaceHeld = true
          this.removeTypedSpace()
          this.start()
        }
      }
    } else if (!event.target.isContentEditable && !event.target.matches(FOCUSABLE)) {
      event.preventDefault()
      if (!event.repeat) this.start()
    }
  }

  // The other mouse buttons open a menu, and the button is then never let go.
  press(event) {
    if (event.button === 0) this.start()
  }

  async start() {
    if (this.held || !this.ready) return

    this.held = true
    this.show("")
    try {
      this.stream = await navigator.mediaDevices.getUserMedia({ audio: true })
    } catch {
      this.held = false
      this.show("Allow the microphone to dictate.", { failed: true })
      return
    }

    // Let go while the browser was still asking for the microphone.
    if (this.held) {
      this.record()
    } else {
      this.release()
    }
  }

  stop() {
    this.spaceHeld = false
    if (!this.held) return

    this.held = false
    if (this.recorder) this.recorder.stop()
  }

  submitted(event) {
    this.uploading = false
    this.formTarget.reset()
    if (!event.detail.success) this.show("That could not be transcribed. Try again.", { failed: true })
  }

  transcriptTargetConnected(element) {
    this.show("")
    this.insert(element.textContent.trim())
    element.remove()
  }

  failureTargetConnected(element) {
    this.show(element.textContent, { failed: true })
    element.remove()
  }

  // The tap that began the hold typed one space before the key repeated.
  removeTypedSpace() {
    const input = this.inputTarget
    const caret = input.selectionStart
    if (input.value[caret - 1] === " ") input.setRangeText("", caret - 1, caret, "end")
  }

  record() {
    const recorder = this.recorder = new MediaRecorder(this.stream)
    const chunks = []
    recorder.addEventListener("dataavailable", event => chunks.push(event.data))
    // The person speaks when this shows, so it waits for the recorder to be running.
    recorder.addEventListener("start", () => {
      this.show("Listening…")
      this.microphoneTarget.classList.add("working-pulse", "text-primary")
    })
    recorder.addEventListener("stop", () => {
      this.release()
      if (this.element.isConnected) this.upload(new Blob(chunks, { type: recorder.mimeType }))
    })
    recorder.start()
  }

  release() {
    this.stream?.getTracks().forEach(track => track.stop())
    this.stream = this.recorder = null
    if (this.hasMicrophoneTarget) this.microphoneTarget.classList.remove("working-pulse", "text-primary")
  }

  upload(recording) {
    if (recording.size === 0) {
      this.show("")
      return
    }

    // "audio/webm;codecs=opus" in Chrome and "audio/mp4" in Safari.
    const type = recording.type.split(";")[0]
    const files = new DataTransfer()
    files.items.add(new File([recording], `dictation.${type.split("/")[1]}`, { type }))
    this.audioTarget.files = files.files
    this.uploading = true
    this.show("Transcribing…", { working: true })
    this.formTarget.requestSubmit()
  }

  insert(text) {
    const input = this.inputTarget
    if (text) {
      const before = input.value.slice(0, input.selectionStart)
      const gap = before && !/\s$/.test(before) ? " " : ""
      input.setRangeText(gap + text, input.selectionStart, input.selectionEnd, "end")
    }
    input.focus()
  }

  get canRecord() {
    return Boolean(navigator.mediaDevices?.getUserMedia && window.MediaRecorder)
  }

  // Not while the reply form is closed or hidden, and not while a recording is on
  // its way: submitting the next one would cancel the answer to the first.
  get ready() {
    const input = this.inputTarget
    return this.canRecord && !this.uploading && !input.disabled && input.offsetParent !== null
  }

  show(message, { working = false, failed = false } = {}) {
    this.statusTarget.textContent = message
    this.statusTarget.classList.toggle("text-error", failed)
    this.spinnerTarget.classList.toggle("hidden", !working)
  }
}
