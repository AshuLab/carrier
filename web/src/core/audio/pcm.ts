// Sound as it travels: 16-bit little-endian mono samples in base64, as `src/audio/pcm.ts` has them, with no `Buffer`.

export function encodeSound(samples: Float32Array): string {
  const bytes = new DataView(new ArrayBuffer(samples.length * 2));
  samples.forEach((sample, at) => bytes.setInt16(at * 2, Math.round(Math.max(-1, Math.min(1, sample)) * 32_767), true));
  return btoa(String.fromCharCode(...new Uint8Array(bytes.buffer))); // shortcut: spreads the whole piece; in slices if a piece passes some 30,000 samples
}

export function decodeSound(text: string): Float32Array {
  const binary = atob(text);
  const bytes = new DataView(Uint8Array.from(binary, (one) => one.charCodeAt(0)).buffer);
  return Float32Array.from({ length: binary.length >> 1 }, (_, at) => bytes.getInt16(at * 2, true) / 32_768);
}
