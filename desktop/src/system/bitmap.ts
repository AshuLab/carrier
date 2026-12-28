/** Four bytes a pixel, blue, green, red and how opaque, as Electron has them. */
export type Bitmap = { data: Buffer; width: number; height: number };

/** The same drawing in one colour, `#RRGGBB`. */
export function tinted({ data, width, height }: Bitmap, color: string): Bitmap {
  const parts = [5, 3, 1].map((at) => Number.parseInt(color.slice(at, at + 2), 16));
  const next = Buffer.alloc(data.length);
  for (let at = 0; at < data.length; at += 4) {
    const opaque = data[at + 3]!;
    for (const [place, part] of parts.entries()) next[at + place] = Math.round((part * opaque) / 255);
    next[at + 3] = opaque;
  }
  return { data: next, width, height };
}

/** Drawings one over another in black, each as opaque as it is told, for an image the Mac colours itself. */
export function layered(width: number, height: number, layers: { image: Bitmap; x?: number; opacity?: number }[]): Bitmap {
  const data = Buffer.alloc(width * height * 4);
  for (const { image, x = 0, opacity = 1 } of layers) {
    const top = Math.round((height - image.height) / 2);
    for (let row = 0; row < image.height; row++)
      for (let column = 0; column < image.width; column++) {
        const at = ((top + row) * width + x + column) * 4 + 3;
        data[at] = Math.max(data[at]!, Math.round(image.data[(row * image.width + column) * 4 + 3]! * opacity));
      }
  }
  return { data, width, height };
}
