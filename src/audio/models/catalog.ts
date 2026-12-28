import type { HearingModel, Model, ModelFile, SpeakingModel } from './model.ts';

// Every model there is: a fixed list, each file pinned to a revision and a checksum (ADR 0023, 0118). A new one is an entry here, and an engine when none here runs it.

type Listed = [path: string, bytes: number, sha256: string];
const huggingFace = (repo: string, revision: string, files: Listed[]): ModelFile[] =>
  files.map(([path, bytes, sha256]) => ({ path, url: `https://huggingface.co/${repo}/resolve/${revision}/${path}`, bytes, sha256 }));

const european = ['bg', 'hr', 'cs', 'da', 'nl', 'en', 'et', 'fi', 'fr', 'de', 'el', 'hu', 'it', 'lv', 'lt', 'mt', 'pl', 'pt', 'ro', 'sk', 'sl', 'es', 'sv', 'ru', 'uk'];
const tokens: Listed = ['tokens.txt', 93_939, 'd58544679ea4bc6ac563d1f545eb7d474bd6cfa467f0a6e2c1dc1c7d37e3c35d'];
const joiner = 6_355_277;

const parakeetUltra: HearingModel = {
  id: 'parakeet-ultra', does: 'hears', engine: 'sherpa', name: 'Parakeet Ultra', maker: 'Moondream, NVIDIA', licence: 'CC-BY-4.0',
  card: 'https://huggingface.co/moondream/parakeet-ultra', languages: european, detectsLanguage: true, partial: 'chunked', inCalls: true,
  files: huggingFace('csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-ultra-int8', '4b0343cafa24552cee726dedd0c36d7aaf97d87d', [
    ['encoder.int8.onnx', 653_312_951, '11c856ea0e80397aeff33bdb14ff80e7adf67d331da1797626a9c57b16aa1250'],
    ['decoder.int8.onnx', 11_845_274, '1fab98fe6c12aded87d2da66272cc9e148d0a0044ce3850a12fe56302ec4a922'],
    ['joiner.int8.onnx', joiner, '8a71aaccfdba3d451775507a889afd2257d2e754463fd81095a8c8f290f924c2'],
    tokens,
  ]),
};
const parakeetV3: HearingModel = {
  ...parakeetUltra, id: 'parakeet-tdt-v3', name: 'Parakeet TDT v3', maker: 'NVIDIA', card: 'https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3',
  files: huggingFace('csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8', '1b9656b62082e659d631466eedad15e7fa75b2e0', [
    ['encoder.int8.onnx', 653_312_901, '75746d7d8c3c386eb12e4a853f97bc821c577f2635aba078777ed3466c5dfd2f'],
    ['decoder.int8.onnx', 11_845_274, '0222a86147299d4dee90edf95b6d13827edb42ad8b7c9cf0b2582f030937c0b5'],
    ['joiner.int8.onnx', joiner, 'cbd02f3696e9944970111fb439d9c3fd365a80374565f13f2b9c7007d253fc98'],
    tokens,
  ]),
};
const whisperTurbo: HearingModel = {
  id: 'whisper-turbo', does: 'hears', engine: 'sherpa', name: 'Whisper large v3 turbo', maker: 'OpenAI', licence: 'MIT',
  card: 'https://huggingface.co/openai/whisper-large-v3-turbo', languages: [...european, 'ar', 'ca', 'gl', 'he', 'hi', 'id', 'ja', 'ko', 'no', 'tr', 'vi', 'zh'], detectsLanguage: true, partial: 'atTheEnd', inCalls: false,
  files: huggingFace('csukuangfj/sherpa-onnx-whisper-turbo', '2ca6ff69fc878651b770880507669577ac41c2ff', [
    ['turbo-encoder.int8.onnx', 674_716_297, 'b02dcdf54f348741e93fe732b67d933c8dcb6735655f710640143081db38878b'],
    ['turbo-decoder.int8.onnx', 361_080_764, '20accd02388482eb3a46bd615631adfdc85e1eb2c7db9ea3f02a40ffe6b81547'],
    ['turbo-tokens.txt', 816_730, 'b34b360dbb493e781e479794586d661700670d65564001f23024971d1f2fa126'],
  ]),
};
const supertonic: SpeakingModel = {
  id: 'supertonic-3', does: 'speaks', engine: 'sherpa', name: 'Supertonic 3', maker: 'Supertone', licence: 'OpenRAIL-M', card: 'https://huggingface.co/Supertone/supertonic-3',
  languages: ['en', 'ko', 'ja', 'ar', 'bg', 'cs', 'da', 'de', 'el', 'es', 'et', 'fi', 'fr', 'hi', 'hr', 'hu', 'id', 'it', 'lt', 'lv', 'nl', 'pl', 'pt', 'ro', 'ru', 'sk', 'sl', 'sv', 'tr', 'uk', 'vi'],
  // in the order `voice.bin` has them, which is what the engine names them by; the names and what each is like are Supertone's own, of its demo
  voices: [
    { id: 'f1', name: 'Sarah', female: true, trait: 'mellow' },
    { id: 'f2', name: 'Lily', female: true, trait: 'playful' },
    { id: 'f3', name: 'Jessica', female: true, trait: 'announcer' },
    { id: 'f4', name: 'Olivia', female: true, trait: 'confident' },
    { id: 'f5', name: 'Emily', female: true, trait: 'gentle' },
    { id: 'm1', name: 'Alex', female: false, trait: 'dynamic' },
    { id: 'm2', name: 'James', female: false, trait: 'deep' },
    { id: 'm3', name: 'Robert', female: false, trait: 'polished' },
    { id: 'm4', name: 'Sam', female: false, trait: 'youthful' },
    { id: 'm5', name: 'Daniel', female: false, trait: 'gentle' },
  ],
  files: huggingFace('csukuangfj2/sherpa-onnx-supertonic-3-tts-int8-2026-05-11', 'cca5a0e6c96e1d2c720986bf7e75fcc81dee3ae4', [
    ['vector_estimator.int8.onnx', 78_400_833, '20cd86fa5c6effedfda0e7cffe5b0569ca401c440a0c3a1d72bf39286c0db3fd'],
    ['text_encoder.int8.onnx', 36_416_150, 'c7befd5ea8c3119769e8a6c1486c4edc6a3bc8365c67621c881bbb774b9902ff'],
    ['vocoder.int8.onnx', 25_991_073, 'e923d60f53f95eb1ce235f1dc33ec56d9c057823c96fa6f8acf98f32b0da6152'],
    ['duration_predictor.int8.onnx', 3_700_147, 'c3eb91414d5ff8a7a239b7fe9e34e7e2bf8a8140d8375ffb14718b1c639325db'],
    ['voice.bin', 517_168, '67d5209b0ee8ce6c74105ffbe12fe6a7628aea3b4ba2fcb308a4a67938a93ce8'],
    ['unicode_indexer.bin', 262_144, '8402ca48e5189a8950138580b0fff64db6f072f24ac07cd54ba8b2fbb9883b30'],
    ['tts.json', 8_253, '42078d3aef1cd43ab43021f3c54f47d2d75ceb4e75f627f118890128b06a0d09'],
  ]),
};

/** The first of each kind is the default. */
export const catalog: Model[] = [parakeetUltra, parakeetV3, whisperTurbo, supertonic];

/** What finds speech in a call: no choice of the person's, downloaded with any model that hears. */
export const speechDetector: ModelFile = {
  path: 'silero_vad.onnx',
  url: 'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/silero_vad.onnx',
  bytes: 643_854,
  sha256: '9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6',
};
