export { default as table } from '../../../../apple/Sources/CarrierCore/Resources/CatppuccinIcons/icons.json';
export const drawings = import.meta.glob<string>('../../../../apple/Sources/CarrierCore/Resources/CatppuccinIcons/*.svg', { eager: true, query: '?raw', import: 'default' });
