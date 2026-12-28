/** Rows as a spreadsheet takes them: a tab or a line inside a cell would make another one. */
export const asTabs = (rows: string[][]) => rows.map((cells) => cells.map((cell) => cell.replace(/\s+/g, ' ').trim()).join('\t')).join('\n');
