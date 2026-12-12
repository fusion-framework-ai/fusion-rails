import { Controller } from "@hotwired/stimulus"

const FOCUSABLE = "input, textarea, select, button, a[href], summary"
// How long Space is held before it dictates, in milliseconds. A tap is shorter, and
// the keyboard's own repeat, which would type more spaces, starts later.
const HOLD = 250
// The capture worklet's pieces are a twentieth of a second, so this many is the
// least that could hold a word.
const SPOKEN = 6
const RATE = 16000
// How long the provider has to answer the last words, in milliseconds.
const PATIENCE = 5000
const UNHEARD = "That could not be transcribed. Try again."

// Dictates into the reply form while Space or the microphone button is held. A live model
// writes the words as they are spoken; any other is sent the recording on release.
export default class extends Controller {
  static targets = ["input", "microphone", "bar", "notice", "spinner", "form", "audio", "opening", "closing",
                    "seconds", "socket", "transcript", "failure"]
  static values = { live: Boolean, worklet: String }

  // Shown only where it works: a browser cannot record on a page not served over
  // HTTPS, and nothing answers a press before this has loaded.
  connect() {
    this.microphoneTarget.classList.toggle("invisible", !this.canRecord)
  }

  disconnect() {
    clearTimeout(this.timer)
    if (this.session) this.end(this.session)
  }

  // A tap of Space in the reply form is a space, so only a held key dictates.
  holdSpace(event) {
    if (event.isComposing || event.ctrlKey || event.metaKey || event.altKey) return

    const typing = event.target === this.inputTarget
    if (!typing && (event.target.isContentEditable || event.target.matches(FOCUSABLE))) return

    if (this.held) {
      event.preventDefault()
    } else if (this.ready) {
      // Outside the reply form Space would scroll the page.
      if (event.repeat || !typing) event.preventDefault()
      if (!event.repeat) {
        clearTimeout(this.timer)
        this.timer = setTimeout(() => this.begin({ typing }), HOLD)
      }
    }
  }

  // Another key going down while Space is still down is fast typing, not a hold.
  typing(event) {
    if (event.code !== "Space") clearTimeout(this.timer)
  }

  // The other mouse buttons open a menu, and the button is then never let go.
  press(event) {
    if (event.button === 0) this.begin()
  }

  release() {
    clearTimeout(this.timer)
    if (this.held) {
      this.held = false
      this.finish()
    }
  }

  // The socket is asked for while the microphone opens. What is said before it is
  // ready is kept, and sent when it is.
  async begin({ typing = false } = {}) {
    if (!this.ready) return

    const session = this.session = { chunks: [], sent: 0, levels: [], typedSpace: typing && this.removeTypedSpace() }
    this.held = true
    this.say("")
    if (this.liveValue) this.openingTarget.requestSubmit()

    try {
      session.stream = await navigator.mediaDevices.getUserMedia({ audio: { channelCount: 1 } })
    } catch {
      return this.fail(session, "Allow the microphone to dictate.")
    }
    try {
      await this.capture(session)
    } catch {
      return this.fail(session, "This browser cannot dictate.")
    }

    if (this.session !== session) {
      // It failed while the microphone was opening, and the microphone is now open.
      this.silence(session)
    } else if (this.held) {
      session.listening = true
      this.element.toggleAttribute("data-listening", true)
      this.beep(session, 660, 880)
    } else {
      this.abandon(session)
    }
  }

  finish() {
    const session = this.session
    // Still opening the microphone: begin() finds the key let go.
    if (!session?.listening) return

    this.silence(session)
    this.beep(session, 880, 660)
    if (session.chunks.length < SPOKEN && !session.range) {
      this.abandon(session)
    } else if (this.liveValue) {
      this.commit(session)
    } else {
      this.upload(session)
    }
  }

  opened(event) {
    if (!event.detail.success && this.session) this.fail(this.session, UNHEARD)
  }

  submitted(event) {
    this.formTarget.reset()
    if (this.session) this.end(this.session)
    if (!event.detail.success) this.say(UNHEARD, { failed: true })
  }

  socketTargetConnected(element) {
    const session = this.session
    const url = element.dataset.url
    element.remove()
    if (!session || session.socket) return

    const socket = session.socket = new WebSocket(`${url}&audio_format=pcm_${RATE}`)
    socket.addEventListener("message", event => this.received(session, JSON.parse(event.data)))
    // Closing it here detaches the session first, so a close is the provider's doing.
    // An error with no close is the page's content security policy refusing the address.
    const lost = () => {
      if (this.session === session) this.fail(session, UNHEARD)
    }
    socket.addEventListener("close", lost)
    socket.addEventListener("error", lost)
  }

  transcriptTargetConnected(element) {
    const text = element.textContent.trim()
    element.remove()
    this.say("")
    if (text) {
      this.write({}, text)
    } else if (this.uploaded?.typedSpace) {
      this.typeSpace()
    }
    this.inputTarget.focus()
  }

  failureTargetConnected(element) {
    const message = element.textContent
    element.remove()
    if (this.session) {
      this.fail(this.session, message)
    } else {
      this.say(message, { failed: true })
    }
  }

  async capture(session) {
    const source = this.source(session)
    const context = session.context

    await context.audioWorklet.addModule(this.workletValue)
    const node = session.node = new AudioWorkletNode(context, "dictation-capture")
    node.port.onmessage = ({ data }) => this.heard(session, data)
    // A node that leads nowhere is not run, so it leads to the speakers, in silence.
    source.connect(node).connect(context.destination)
  }

  // The browser brings the microphone down to the rate the provider takes. Firefox
  // refuses to, so there the context keeps the microphone's rate and the worklet does it.
  source(session) {
    try {
      session.context = new AudioContext({ sampleRate: RATE })
      return session.context.createMediaStreamSource(session.stream)
    } catch {
      session.context?.close()
      session.context = new AudioContext()
      return session.context.createMediaStreamSource(session.stream)
    }
  }

  heard(session, pcm) {
    if (!session.listening) return

    session.chunks.push(pcm)
    this.meter(session, pcm)
    this.flush(session)
  }

  received(session, message) {
    if (this.session !== session) return

    switch (message.message_type) {
      case "session_started":
        session.open = true
        this.flush(session)
        break
      case "partial_transcript":
        this.write(session, message.text)
        break
      case "committed_transcript":
        this.write(session, message.text)
        if (session.ended) this.settle(session)
        break
      default:
        if (message.error) this.fail(session, UNHEARD)
    }
  }

  flush(session) {
    if (!session.open) return

    while (session.sent < session.chunks.length) {
      const pcm = session.chunks[session.sent++]
      session.socket.send(JSON.stringify({
        message_type: "input_audio_chunk",
        audio_base_64: btoa(String.fromCharCode(...new Uint8Array(pcm.buffer))),
        sample_rate: RATE,
        commit: Boolean(session.ended) && session.sent === session.chunks.length
      }))
    }
  }

  // The provider settles the text when a piece of audio says to, so the last piece
  // is a moment of silence that says it.
  commit(session) {
    session.ended = true
    session.chunks.push(new Int16Array(RATE / 20))
    session.deadline = setTimeout(() => this.settle(session), PATIENCE)
    this.flush(session)
  }

  settle(session) {
    this.end(session)
    if (session.typedSpace && !session.range?.length) this.typeSpace()
    this.inputTarget.focus()
  }

  upload(session) {
    const files = new DataTransfer()
    files.items.add(new File([wav(session.chunks)], "dictation.wav", { type: "audio/wav" }))
    this.audioTarget.files = files.files
    this.uploaded = session
    this.say("Transcribing…", { working: true })
    this.formTarget.requestSubmit()
  }

  // Held long enough to start, and let go before a word could be said.
  abandon(session) {
    this.end(session)
    if (session.typedSpace) this.typeSpace()
  }

  fail(session, message) {
    const failedAlready = session.over
    this.end(session)
    if (!failedAlready) {
      if (session.typedSpace && !session.range) this.typeSpace()
      this.say(message, { failed: true })
    }
  }

  silence(session) {
    if (session.listening) {
      session.listening = false
      this.element.toggleAttribute("data-listening", false)
      this.barTargets.forEach(bar => bar.style.height = "")
    }
    session.stream?.getTracks().forEach(track => track.stop())
    if (session.node) session.node.port.onmessage = null
    if (session.context && !session.closing) {
      session.closing = true
      // Left open long enough for the closing beep.
      setTimeout(() => session.context.close(), 400)
    }
  }

  end(session) {
    this.silence(session)
    if (session.over) return

    session.over = true
    if (this.session === session) this.session = null
    clearTimeout(session.deadline)
    session.socket?.close()
    // The provider charges for what it was sent, whatever came of it.
    if (session.sent && this.hasClosingTarget) {
      this.secondsTarget.value = (session.sent / 20).toFixed(1)
      this.closingTarget.requestSubmit()
    }
  }

  // The words replace the ones written for this dictation so far: the provider sends
  // the whole of what it has heard each time.
  write(session, text) {
    const input = this.inputTarget
    if (!session.range) {
      const start = input.selectionStart
      const before = input.value.slice(0, start)
      session.range = { start, length: input.selectionEnd - start, gap: before && !/\s$/.test(before) ? " " : "" }
    }

    const { start, length, gap } = session.range
    const words = text ? gap + text : ""
    input.setRangeText(words, start, start + length, "end")
    session.range.length = words.length
  }

  // The newest level joins the right of the bars, so they scroll as the person speaks.
  // The square root lifts quiet speech, which would otherwise barely move them.
  meter(session, pcm) {
    const power = pcm.reduce((sum, sample) => sum + sample * sample, 0) / pcm.length
    const level = Math.min(1, Math.sqrt(Math.sqrt(power) / 32768 * 4))
    session.levels = [...session.levels, level].slice(-this.barTargets.length)
    this.barTargets.forEach((bar, index) => {
      bar.style.height = `${Math.max(15, (session.levels[index] || 0) * 100)}%`
    })
  }

  beep(session, ...notes) {
    const context = session.context
    notes.forEach((note, index) => {
      const at = context.currentTime + index * 0.08
      const oscillator = context.createOscillator()
      const gain = context.createGain()
      oscillator.frequency.value = note
      gain.gain.setValueAtTime(0.05, at)
      gain.gain.exponentialRampToValueAtTime(0.0001, at + 0.08)
      oscillator.connect(gain).connect(context.destination)
      oscillator.start(at)
      oscillator.stop(at + 0.08)
    })
  }

  // The tap that began the hold typed one space before the hold was long enough.
  removeTypedSpace() {
    const input = this.inputTarget
    const caret = input.selectionStart
    const typed = input.value[caret - 1] === " "
    if (typed) input.setRangeText("", caret - 1, caret, "end")
    return typed
  }

  typeSpace() {
    const input = this.inputTarget
    input.setRangeText(" ", input.selectionStart, input.selectionEnd, "end")
  }

  say(message, { working = false, failed = false } = {}) {
    this.noticeTarget.textContent = message
    this.noticeTarget.classList.toggle("text-error", failed)
    this.spinnerTarget.classList.toggle("hidden", !working)
  }

  get canRecord() {
    return Boolean(navigator.mediaDevices?.getUserMedia && window.AudioWorkletNode)
  }

  // Not while the reply form is closed or hidden, and not while a dictation is
  // still being heard or transcribed.
  get ready() {
    const input = this.inputTarget
    return this.canRecord && !this.session && !input.disabled && input.offsetParent !== null
  }
}

function wav(chunks) {
  const samples = chunks.reduce((total, chunk) => total + chunk.length, 0)
  const view = new DataView(new ArrayBuffer(44 + samples * 2))
  const text = (offset, value) => [...value].forEach((letter, index) => view.setUint8(offset + index, letter.charCodeAt(0)))

  text(0, "RIFF")
  view.setUint32(4, 36 + samples * 2, true)
  text(8, "WAVEfmt ")
  view.setUint32(16, 16, true)
  view.setUint16(20, 1, true)
  view.setUint16(22, 1, true)
  view.setUint32(24, RATE, true)
  view.setUint32(28, RATE * 2, true)
  view.setUint16(32, 2, true)
  view.setUint16(34, 16, true)
  text(36, "data")
  view.setUint32(40, samples * 2, true)
  chunks.reduce((offset, chunk) => {
    chunk.forEach((sample, index) => view.setInt16(offset + index * 2, sample, true))
    return offset + chunk.length * 2
  }, 44)

  return view.buffer
}
