export { default as table } from '../../../../apple/Sources/CarrierCore/Resources/SymbolsIcons/icons.json';
export const drawings = import.meta.glob<string>('../../../../apple/Sources/CarrierCore/Resources/SymbolsIcons/*.svg', { eager: true, query: '?raw', import: 'default' });
