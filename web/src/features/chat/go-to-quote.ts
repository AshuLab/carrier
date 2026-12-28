import { findQuote } from '../../core/message/quote-source.ts';

/** On an agent's text: what is selected in it can be answered, and a quote is looked for there. */
export const SAID = 'data-said';
const SHOWN_MS = 3000;

function rangeOf(quote: string, said: Element): Range | undefined {
  const nodes: { node: Node; start: number }[] = [];
  const walker = document.createTreeWalker(said, NodeFilter.SHOW_TEXT);
  let text = '';
  for (let node = walker.nextNode(); node !== null; node = walker.nextNode()) {
    nodes.push({ node, start: text.length });
    text += node.nodeValue ?? '';
  }
  const found = findQuote(quote, text);
  if (found === undefined) return undefined;
  const range = document.createRange();
  const last = found.end - 1;
  const holds = (at: number) => nodes.findLast(({ start }) => start <= at)!;
  const [first, end] = [holds(found.start), holds(last)];
  range.setStart(first.node, found.start - first.start);
  range.setEnd(end.node, last - end.start + 1);
  return range;
}

/** Goes to the nearest text before `from` that has these words, and lights them up for a moment. Nothing happens when none does. */
export function goToQuote(from: Element, quote: string): void {
  const before = [...document.querySelectorAll(`[${SAID}]`)].filter((said) => from.compareDocumentPosition(said) & Node.DOCUMENT_POSITION_PRECEDING).reverse();
  for (const said of before) {
    const range = rangeOf(quote, said);
    if (range === undefined) continue;
    const go = () => range.startContainer.parentElement?.scrollIntoView({ block: 'center' });
    go();
    requestAnimationFrame(go); // what was off the screen has its real height only once it is drawn
    const light = new Highlight(range);
    CSS.highlights.set('quote', light);
    setTimeout(() => CSS.highlights.get('quote') === light && CSS.highlights.delete('quote'), SHOWN_MS);
    return;
  }
}
