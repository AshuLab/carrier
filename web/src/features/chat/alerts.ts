/** A piece of a message as Markdown reads it. */
type Node = { type: string; value?: string; children?: Node[]; data?: { hProperties?: Record<string, string> } };
export const alertKinds = ['note', 'tip', 'important', 'warning', 'caution'] as const;
export type AlertKind = (typeof alertKinds)[number];
export const isAlert = (kind: unknown): kind is AlertKind => alertKinds.includes(kind as AlertKind);

/** Marks a quote that begins with `[!NOTE]` or another of GitHub's five, and takes the mark out of its words. */
export function markAlerts() {
  const walk = (node: Node): void => {
    const [first] = node.type === 'blockquote' ? (node.children?.[0]?.children ?? []) : [];
    const [mark, kind] = /^\[!(\w+)\][ \t]*\n?/.exec(first?.value ?? '') ?? [];
    if (mark && isAlert(kind!.toLowerCase())) {
      first!.value = first!.value!.slice(mark.length);
      node.data = { hProperties: { 'data-alert': kind!.toLowerCase() } };
    }
    node.children?.forEach(walk);
  };
  return walk;
}
