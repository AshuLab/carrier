import { diagramColors, type Rgb } from './diagram-colors.ts';

export type Picture = { address: string; width: number; height: number };

/** A color of the page, whatever it is written in, as Mermaid can mix it. */
function colorOf(name: string): Rgb {
  const pencil = new OffscreenCanvas(1, 1).getContext('2d')!;
  pencil.fillStyle = getComputedStyle(document.documentElement).getPropertyValue(name);
  pencil.fillRect(0, 0, 1, 1);
  const [red = 0, green = 0, blue = 0] = pencil.getImageData(0, 0, 1, 1).data;
  return [red, green, blue];
}

/** Mermaid's drawing as a picture: as an image it can run nothing and ask for nothing, and the styles it brings, which the page's policy refuses, work inside it. */
export async function drawDiagram(source: string): Promise<Picture> {
  const { default: mermaid } = await import('mermaid'); // only for a message that has one
  const isDark = document.documentElement.classList.contains('dark');
  const themeVariables = diagramColors({ isDark, paper: colorOf('--background'), ink: colorOf('--foreground'), accent: colorOf('--primary') });
  const { svg, width, height } = await mermaid.render('diagram', source, { config: { securityLevel: 'strict', theme: 'base', themeVariables, fontFamily: 'system-ui, sans-serif' } });
  const sized = svg.replace(/^<svg([^>]*?) width="100%"/, `<svg$1 width="${width}" height="${height}"`);
  return { address: `data:image/svg+xml;charset=utf-8,${encodeURIComponent(sized)}`, width, height };
}
