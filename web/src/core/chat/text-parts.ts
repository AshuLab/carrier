export type TextPart = { is: 'text'; text: string } | { is: 'details'; summary: string; text: string; isOpen: boolean };

/** A message cut at its `<details>`, the one piece of HTML agents fold things with. One inside a block of code, or that never ends, is text. */
export function textParts(text: string): TextPart[] {
  if (text.includes('<details') === false) return [{ is: 'text', text }];
  const parts: TextPart[] = [];
  let plain: string[] = [];
  let inside: { lines: string[]; depth: number; isOpen: boolean } | undefined;
  let fence: string | undefined;
  const close = () => {
    if (plain.join('').trim() !== '') parts.push({ is: 'text', text: plain.join('\n') });
    plain = [];
  };
  for (const line of text.split('\n')) {
    const mark = /^\s*(`{3,}|~{3,})/.exec(line)?.[1];
    if (mark) fence = fence === undefined ? mark : mark.startsWith(fence) ? undefined : fence;
    const isCode = fence !== undefined || mark !== undefined;
    const opens = isCode ? null : /^\s*<details(\s+open)?\s*>(.*)$/i.exec(line);
    const ends = isCode === false && /<\/details>\s*$/i.test(line);
    if (inside === undefined && opens) {
      inside = { lines: opens[2] === '' ? [] : [opens[2]!.replace(/<\/details>\s*$/i, '')], depth: 1, isOpen: opens[1] !== undefined };
    } else if (inside === undefined) plain.push(line);
    else {
      if (opens) inside.depth += 1;
      if (ends === false || inside.depth > 1) inside.lines.push(line);
      else inside.lines.push(line.replace(/<\/details>\s*$/i, ''));
    }
    if (inside && ends && (inside.depth -= 1) === 0) {
      close();
      const [, summary = '', rest] = /^\s*<summary>([^]*?)<\/summary>([^]*)$/i.exec(inside.lines.join('\n')) ?? [];
      parts.push({ is: 'details', summary: summary.replace(/<[^>]+>/g, '').trim(), text: (rest ?? inside.lines.join('\n')).trim(), isOpen: inside.isOpen });
      inside = undefined;
    }
  }
  if (inside) plain.push(`<details${inside.isOpen ? ' open' : ''}>`, ...inside.lines);
  close();
  return parts;
}
