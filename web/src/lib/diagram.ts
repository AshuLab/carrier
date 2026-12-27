export type Picture = { address: string; width: number; height: number };

/** Mermaid's drawing as a picture: as an image it can run nothing and ask for nothing, and the styles it brings, which the page's policy refuses, work inside it. */
export async function drawDiagram(source: string, isDark: boolean): Promise<Picture> {
  const { default: mermaid } = await import('mermaid'); // only for a message that has one
  const { svg, width, height } = await mermaid.render('diagram', source, { config: { securityLevel: 'strict', theme: isDark ? 'dark' : 'default' } });
  const sized = svg.replace(/^<svg([^>]*?) width="100%"/, `<svg$1 width="${width}" height="${height}"`);
  return { address: `data:image/svg+xml;charset=utf-8,${encodeURIComponent(sized)}`, width, height };
}
