export type Rgb = [red: number, green: number, blue: number];
export type PageColors = { isDark: boolean; paper: Rgb; ink: Rgb; accent: Rgb };

/** The hues that tell one part from another, the same as the Mac app's diagrams. */
const hues: Rgb[] = [[91, 143, 249], [90, 216, 166], [246, 189, 22], [232, 104, 74], [109, 200, 236], [146, 112, 202]];
const amber: Rgb = [245, 166, 35];

/** `share` of `over` on `under`, as a color Mermaid reads. */
const mix = (under: Rgb, over: Rgb, share: number) => `#${under.map((part, at) => Math.round(part + (over[at]! - part) * share).toString(16).padStart(2, '0')).join('')}`;

/** The variables of Mermaid's `base` theme, in the colors of the page: every text in the ink, and each part a tint of its hue under it. */
export function diagramColors({ isDark, paper, ink, accent }: PageColors): Record<string, string | boolean> {
  const on = (over: Rgb, share: number) => mix(paper, over, share);
  const text = on(ink, 0.94);
  const line = on(ink, 0.55);
  const fill = isDark ? 0.24 : 0.16;
  const parts = hues.flatMap((hue, at) => [
    [`pie${at + 1}`, on(hue, 0.7)], [`git${at}`, on(hue, 0.8)], [`gitBranchLabel${at}`, mix(hue, [0, 0, 0], 0.85)], [`gitInv${at}`, text],
    [`cScale${at}`, on(hue, fill + 0.06)], [`cScaleLabel${at}`, text], [`cScalePeer${at}`, on(hue, 0.6)], [`fillType${at}`, on(hue, fill)],
  ]);
  const more = hues.flatMap((hue, at) => [[`pie${at + 7}`, on(hue, 0.45)], [`cScale${at + 6}`, on(hue, fill)], [`cScaleLabel${at + 6}`, text]]);
  return {
    darkMode: isDark, background: on(ink, 0), fontFamily: 'system-ui, sans-serif', fontSize: '14px',
    primaryColor: on(accent, fill), primaryBorderColor: on(accent, 0.65), primaryTextColor: text,
    secondaryColor: on(hues[1]!, fill), secondaryBorderColor: on(hues[1]!, 0.6), secondaryTextColor: text,
    tertiaryColor: on(ink, 0.05), tertiaryBorderColor: on(ink, 0.22), tertiaryTextColor: text,
    mainBkg: on(accent, fill), nodeBorder: on(accent, 0.65), nodeTextColor: text,
    lineColor: line, textColor: text, titleColor: text, edgeLabelBackground: on(ink, 0.08), clusterBkg: on(ink, 0.04), clusterBorder: on(ink, 0.22), errorBkgColor: on(hues[3]!, fill), errorTextColor: text,
    actorBkg: on(accent, fill), actorBorder: on(accent, 0.65), actorTextColor: text, actorLineColor: on(ink, 0.3),
    signalColor: line, signalTextColor: text, labelBoxBkgColor: on(ink, 0.1), labelBoxBorderColor: on(ink, 0.3), labelTextColor: text, loopTextColor: text,
    activationBkgColor: on(accent, 0.35), activationBorderColor: on(accent, 0.65), sequenceNumberColor: on(ink, 0),
    noteBkgColor: on(amber, fill), noteBorderColor: on(amber, 0.6), noteTextColor: text,
    sectionBkgColor: on(accent, 0.1), altSectionBkgColor: on(ink, 0), sectionBkgColor2: on(accent, 0.1), taskBkgColor: on(accent, 0.35), taskBorderColor: on(accent, 0.65), taskTextColor: text, taskTextOutsideColor: text, taskTextLightColor: text, taskTextDarkColor: text,
    activeTaskBkgColor: on(accent, 0.55), activeTaskBorderColor: on(accent, 0.8), doneTaskBkgColor: on(ink, 0.18), doneTaskBorderColor: on(ink, 0.35), critBkgColor: on(hues[3]!, 0.4), critBorderColor: on(hues[3]!, 0.75), gridColor: on(ink, 0.2), todayLineColor: on(hues[3]!, 0.8),
    pieTitleTextColor: text, pieSectionTextColor: text, pieLegendTextColor: text, pieStrokeColor: on(ink, 0), pieOuterStrokeColor: on(ink, 0.2), pieOpacity: '1', commitLabelColor: text, commitLabelBackground: on(ink, 0.08), tagLabelColor: text, tagLabelBackground: on(accent, fill), tagLabelBorder: on(accent, 0.65),
    labelColor: text, stateLabelColor: text, stateBkg: on(accent, fill), compositeBackground: on(ink, 0.04), compositeTitleBackground: on(ink, 0.08), altBackground: on(ink, 0.07), innerEndBackground: line, specialStateColor: line, transitionColor: line, transitionLabelColor: text, classText: text, relationColor: line, relationLabelColor: text, relationLabelBackground: on(ink, 0.08), attributeBackgroundColorOdd: on(ink, 0.03), attributeBackgroundColorEven: on(ink, 0.08),
    ...Object.fromEntries([...parts, ...more]),
  };
}
