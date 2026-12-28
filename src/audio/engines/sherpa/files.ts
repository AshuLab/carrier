import { join } from 'node:path';
import { AudioRefused } from '../../refused.ts';
import type { Model } from '../../models/model.ts';

/** The file of a model whose path holds `part`. */
export function fileWith(model: Model, folder: string, part: string): string {
  const file = model.files.find((each) => each.path.includes(part));
  if (!file) throw new Error(`the model lists no ${part} file`);
  return join(folder, file.path);
}

export const couldNotLoad = (model: string, error: unknown): AudioRefused => {
  // sherpa ends its message with its whole configuration
  const detail = (error instanceof Error ? error.message : String(error)).split(/\.? Config:/)[0]!;
  return new AudioRefused('audio.couldNotLoad', `The model ${model} could not be loaded: ${detail}`, { model, detail });
};
