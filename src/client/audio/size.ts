/** A size on the disk, in the units the system counts it. */
export function sizeWords(bytes: number, locale: string): string {
  const [unit, one, maximumFractionDigits] = bytes >= 1e9 ? (['gigabyte', 1e9, 1] as const) : (['megabyte', 1e6, 0] as const);
  return new Intl.NumberFormat(locale, { style: 'unit', unit, maximumFractionDigits }).format(bytes / one);
}
