import { expect, test } from 'vitest';
import { fakeService, settled } from '../../../../src/client/base/fake.ts';
import { hostConnection } from '../../../../src/client/host/host.ts';
import { projectImages } from './icon-images.ts';

test('the picture of a project is asked for once, and again only when it is another or did not come', async () => {
  const { open, opened } = fakeService();
  const host = hostConnection(open);
  host.start();
  const service = opened[0]!;
  service.hello();
  const images = projectImages(host);
  const asks = () => service.sent.filter(({ cmd }) => cmd === 'getProjectIconImage').length;
  const [plain, first, second] = [{ path: '/a' }, { path: '/b', icon: { image: 'one.png' } }, { path: '/b', icon: { image: 'two.png' } }];
  void images.ask([plain, first]);
  void images.ask([first]);
  expect(asks()).toBe(1);
  await service.refuse(service.take('getProjectIconImage'), 'project.missing');
  void images.ask([first]);
  await service.reply(service.take('getProjectIconImage'), { image: { mime: 'image/png', data: 'AA==' } });
  await settled();
  expect([images.find(first), images.find(second), images.find(plain)]).toEqual(['data:image/png;base64,AA==', undefined, undefined]);
  void images.ask([first, second]);
  expect(asks()).toBe(1);
});
