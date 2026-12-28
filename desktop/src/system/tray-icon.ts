import { join } from 'node:path';
import { nativeImage, type NativeImage } from 'electron';
import { layered, type Bitmap } from './bitmap.ts';

const BLINK_MS = 900;
const LATE_MS = 250;
const FRAMES = 9;
/** Two pixels to the point. */
const SCALE = 2;
const GAP = 4 * SCALE;

const bitmapOf = (image: NativeImage, scaleFactor = 1): Bitmap => {
  const { width, height } = image.getSize();
  return { data: image.toBitmap({ scaleFactor }), width: width * scaleFactor, height: height * scaleFactor };
};
/** From a tenth to whole and back. */
const fade = (at: number) => 0.55 - 0.45 * Math.cos((2 * Math.PI * at) / BLINK_MS);

/** The pictures of the menu bar's icon: the logo, the steps of its trail blinking, and the cup beside it. */
export function trayPictures(assets: string) {
  const [body, first, second] = ['body', 'trail-1', 'trail-2'].map((part) => bitmapOf(nativeImage.createFromPath(join(assets, `tray-${part}.png`)))) as [Bitmap, Bitmap, Bitmap];
  const cup = bitmapOf(nativeImage.createMenuSymbol('cup.and.saucer.fill'), SCALE);
  const picture = (awake: boolean, [one, other]: [number, number]) => {
    const width = body.width + (awake ? GAP + cup.width : 0);
    const { data, height } = layered(width, body.height, [{ image: body }, { image: first, opacity: one }, { image: second, opacity: other }, ...(awake ? [{ image: cup, x: body.width + GAP }] : [])]);
    const image = nativeImage.createFromBitmap(data, { width, height, scaleFactor: SCALE });
    image.setTemplateImage(true);
    return image;
  };
  const steps = (awake: boolean) => ({
    still: picture(awake, [1, 1]),
    moving: Array.from({ length: FRAMES }, (_, frame) => (frame * BLINK_MS) / FRAMES).map((at) => picture(awake, [fade(at), fade(at - LATE_MS)])),
  });
  return { plain: steps(false), awake: steps(true), everyMs: BLINK_MS / FRAMES };
}
