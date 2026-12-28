const locale = navigator.language;
const names = new Intl.DisplayNames(locale, { type: 'language' });
export const languageName = (code: string) => {
  const name = names.of(code) ?? code;
  return name.charAt(0).toLocaleUpperCase(locale) + name.slice(1);
};
const inMegabytes = new Intl.NumberFormat(locale, { style: 'unit', unit: 'megabyte', maximumFractionDigits: 0 });
const inGigabytes = new Intl.NumberFormat(locale, { style: 'unit', unit: 'gigabyte', maximumFractionDigits: 1 });
/** A size on the disk, in the units the system counts it. */
export const megabytes = (bytes: number) => (bytes >= 1e9 ? inGigabytes.format(bytes / 1e9) : inMegabytes.format(bytes / 1e6));
