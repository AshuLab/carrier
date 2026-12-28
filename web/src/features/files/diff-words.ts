import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
export const diffWords = { unified: copy.choiceDiffUnified(locale), split: copy.choiceDiffSplit(locale) };
