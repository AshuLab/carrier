import type { KeptFiles } from '../core/message/aside.ts';
import { legibilityOf, MEASURED } from '../core/preferences/background.ts';
import { PictureRefused, type Pictures } from '../core/preferences/background-store.ts';
import { localFile } from './local-file.ts';

export const MOST_MEGABYTES = 40;
const LONGEST_SIDE = 3840;
const presets = import.meta.glob<string>('../../../apple/Sources/CarrierCore/Resources/BackgroundPresets/*.jpg', { eager: true, query: '?url', import: 'default' });
const presetUrl = new Map(Object.entries(presets).map(([path, url]) => [path.slice(path.lastIndexOf('/') + 1, -'.jpg'.length), url]));

function canvasOf(image: CanvasImageSource, width: number, height: number) {
  const canvas = new OffscreenCanvas(width, height);
  const drawing = canvas.getContext('2d')!;
  drawing.fillStyle = 'white'; // a JPEG has nothing see-through
  drawing.fillRect(0, 0, width, height);
  drawing.imageSmoothingQuality = 'high';
  drawing.drawImage(image, 0, 0, width, height);
  return { canvas, drawing };
}

/** The page's policy lets a picture be of the page itself or `data:`, and not `blob:`. */
const addressOf = (bytes: Uint8Array) =>
  new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result as string);
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(new Blob([bytes as Uint8Array<ArrayBuffer>], { type: 'image/jpeg' }));
  });
const keptAs = (name: string) => `background/${name}`;

/** The pictures of the window's background, where the browser keeps files. */
export const browserPictures = (kept: KeptFiles): Pictures => ({
  preset: (name) => presetUrl.get(name)!,
  keep: async (file) => {
    if (file.size > MOST_MEGABYTES * 1024 * 1024) throw new PictureRefused('tooLarge');
    await file.slice(0, 1).arrayBuffer().catch(() => {
      throw new PictureRefused('unreadable');
    });
    const image = await createImageBitmap(file).catch(() => {
      throw new PictureRefused('notAnImage');
    });
    const scale = Math.min(1, LONGEST_SIDE / Math.max(image.width, image.height));
    const { canvas } = canvasOf(image, Math.max(1, Math.round(image.width * scale)), Math.max(1, Math.round(image.height * scale)));
    image.close();
    const name = crypto.randomUUID();
    const copy = await canvas.convertToBlob({ type: 'image/jpeg', quality: 0.9 });
    await kept.put(keptAs(name), [localFile(new File([copy], name))]);
    return name;
  },
  read: async (name) => {
    const [file] = await kept.take(keptAs(name));
    return file && addressOf(await file.read(0, file.size));
  },
  remove: (name) => kept.remove(keptAs(name)),
  measure: async (source) => {
    const image = new Image();
    image.src = source;
    try {
      await image.decode();
    } catch (error) {
      console.error('The background picture could not be measured', error);
      return undefined;
    }
    const pointsAt = (side: number) => canvasOf(image, side, side).drawing.getImageData(0, 0, side, side).data;
    return legibilityOf(pointsAt(MEASURED.coarse), pointsAt(MEASURED.fine));
  },
});
