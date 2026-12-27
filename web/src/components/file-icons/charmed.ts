export { default as table } from '../../../../apple/Sources/CarrierCore/Resources/CharmedIcons/icons.json';
export const drawings = import.meta.glob<string>('../../../../apple/Sources/CarrierCore/Resources/CharmedIcons/*.svg', { eager: true, query: '?raw', import: 'default' });
