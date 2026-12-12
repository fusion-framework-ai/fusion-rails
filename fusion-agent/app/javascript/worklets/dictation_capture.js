const RATE = 16000

// Hands the microphone to the dictation controller a twentieth of a second at a time,
// as 16-bit samples at 16 kHz: the form both the provider's socket and a WAV file take.
class DictationCapture extends AudioWorkletProcessor {
  constructor() {
    super()
    this.piece = new Int16Array(RATE / 20)
    this.filled = 0
    this.sum = 0
    this.count = 0
    this.phase = 0
  }

  // A context that kept the microphone's own rate is brought down here: each sample
  // out is the mean of the samples that came in since the last.
  process([[channel]]) {
    if (channel) {
      for (const sample of channel) {
        this.sum += sample
        this.count++
        this.phase += RATE
        if (this.phase >= sampleRate) {
          this.phase -= sampleRate
          this.piece[this.filled++] = Math.max(-1, Math.min(1, this.sum / this.count)) * 32767
          this.sum = this.count = 0
          if (this.filled === this.piece.length) {
            this.port.postMessage(this.piece.slice())
            this.filled = 0
          }
        }
      }
    }
    return true
  }
}

registerProcessor("dictation-capture", DictationCapture)
