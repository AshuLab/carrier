export { default as table } from '../../../../apple/Sources/CarrierCore/Resources/FileIcons/icons.json';
export const drawings = import.meta.glob<string>('../../../../apple/Sources/CarrierCore/Resources/FileIcons/*.svg', { eager: true, query: '?raw', import: 'default' });
