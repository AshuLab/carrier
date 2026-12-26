// Runs on the audio thread: gives the page what the microphone hears, in pieces of a tenth of a second.
registerProcessor(
  'carrier-capture',
  class extends AudioWorkletProcessor {
    piece = new Float32Array(Math.round(sampleRate / 10));
    length = 0;
    process([input]) {
      for (const sample of input[0] ?? []) {
        this.piece[this.length++] = sample;
        if (this.length < this.piece.length) continue;
        this.port.postMessage(this.piece.slice());
        this.length = 0;
      }
      return true;
    }
  },
);
