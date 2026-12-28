/** A piece of a message as Markdown reads it. */
type Node = { type: string; value?: string; url?: string; children?: Node[] };
export const FILE = 'carrier-file:';
const linkTo = (name: string, child: Node): Node => ({ type: 'link', url: `${FILE}${encodeURIComponent(name)}`, children: [child] });

/** The text cut at each name, longest first so that `src/a.ts` is not cut at `a.ts`. */
function cut(text: string, names: string[]): Node[] {
  const pattern = new RegExp(`(?<![\\w/.-])(${names.toSorted((a, b) => b.length - a.length).map(RegExp.escape).join('|')})(?![\\w/-])`, 'g');
  return text.split(pattern).map((value, at) => (at % 2 === 1 ? linkTo(value, { type: 'inlineCode', value }) : { type: 'text', value }));
}

/** Makes a link of each file that a message names, in its words and in its code spans; what it already links and its blocks of code are left alone. */
export function linkFiles(names: string[]) {
  const walk = (node: Node): Node => {
    if (node.children === undefined || node.type === 'link') return node;
    node.children = node.children.flatMap((child) => {
      const { type, value = '' } = child;
      if (type === 'inlineCode' && names.includes(value)) return [linkTo(value, child)];
      return type === 'text' ? cut(value, names) : [walk(child)];
    });
    return node;
  };
  return () => (tree: Node) => void (names.length > 0 && walk(tree));
}
