import { expect, test } from 'vitest';
import { fakeService, settled } from '../../../../src/client/base/fake.ts';
import { hostConnection } from '../../../../src/client/host/host.ts';
import { usageStore } from './usage.ts';

test('the quotas are of every account whatever the filter is, and the answer of an older filter is dropped', async () => {
  const { open, opened } = fakeService();
  const host = hostConnection(open, 50);
  host.start();
  const service = opened[0]!;
  const usage = usageStore(host);
  await usage.readUnlessRecent(); // the connection says that there is none
  expect(usage.state()).toMatchObject({ loading: false, problem: undefined });
  service.hello();
  await settled();
  void usage.readUnlessRecent();
  await service.reply(service.take('usage'), { quotas: [] });

  void usage.filter({ days: 7 });
  const old = service.take('usage');
  void usage.filter({ account: 'work' });
  await service.reply(service.take('usage'), { quotas: ['work', 'home'] });
  const narrowed = service.take('usage');
  expect(narrowed).toMatchObject({ days: 7, account: 'work' });
  await service.reply(narrowed, { quotas: ['work'] });
  await service.reply(old, { quotas: ['old'] });
  expect(usage.state()).toMatchObject({ quotas: ['work', 'home'], value: { quotas: ['work'] }, loading: false });

  void usage.checkAgain();
  const first = service.take('usage');
  expect(first).toMatchObject({ refresh: true });
  await service.reply(first, { quotas: ['work', 'home'] });
  expect(service.take('usage')).not.toHaveProperty('refresh'); // the accounts are asked once
  host.stop();
});
