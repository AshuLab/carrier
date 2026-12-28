/** What a host keeps of a project's picture. */
const MOST_BYTES = 32 * 1024;

const read = (blob: Blob) => new Promise<string>((resolve, reject) => {
  const reader = new FileReader();
  reader.onload = () => resolve(String(reader.result).split(',')[1] ?? '');
  reader.onerror = () => reject(reader.error ?? new Error('unreadable'));
  reader.readAsDataURL(blob);
});

/** A picture made small and square, as a project's icon. Refused as `tooDetailed` when no size of it is small enough, and by the browser when it is not a picture. */
export async function iconOf(file: Blob): Promise<{ mime: 'image/png' | 'image/jpeg'; data: string }> {
  const picture = await createImageBitmap(file);
  try {
    const side = Math.min(picture.width, picture.height);
    for (const [size, mime] of [[128, 'image/png'], [128, 'image/jpeg'], [64, 'image/png'], [64, 'image/jpeg']] as const) {
      const canvas = new OffscreenCanvas(size, size);
      canvas.getContext('2d')!.drawImage(picture, (picture.width - side) / 2, (picture.height - side) / 2, side, side, 0, 0, size, size);
      const made = await canvas.convertToBlob({ type: mime, quality: 0.85 });
      if (made.size <= MOST_BYTES) return { mime, data: await read(made) };
    }
  } finally {
    picture.close();
  }
  throw new Error('tooDetailed');
}
