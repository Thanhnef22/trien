import { randomUUID } from 'node:crypto';
import type { ActivityRecord } from '../src/activities/activity';
import type { SyncPage } from '../src/sync/sync.service';
import { TestApp } from './test-app';
import { activity, line } from './tracks';

describe('đồng bộ', () => {
  let api: TestApp;
  let token: string;

  beforeEach(async () => {
    api = await TestApp.start();
    token = (await api.signUp()).accessToken;
  });
  afterEach(() => api.stop());

  const save = async () => {
    const response = await api
      .call(
        'put',
        `/activities/${randomUUID()}`,
        token,
        activity(line({ toM: 90 })),
      )
      .expect(200);
    return response.body as ActivityRecord;
  };
  const sync = async (query = '') =>
    (await api.call('get', `/sync${query}`, token).expect(200))
      .body as SyncPage;

  it('máy mới nhận mọi buổi, hỏi lại thì không còn gì', async () => {
    expect(await sync()).toEqual({
      activities: [],
      revision: 0,
      hasMore: false,
    });
    const saved = await save();
    expect(await sync()).toEqual({
      activities: [saved],
      revision: saved.revision,
      hasMore: false,
    });
    expect(await sync(`?since=${saved.revision}`)).toMatchObject({
      activities: [],
      revision: saved.revision,
    });
  });

  it('/sync chia trang không sót buổi nào', async () => {
    const saved: ActivityRecord[] = [];
    for (let i = 0; i < 5; i++) saved.push(await save());
    // Sửa buổi đầu: nó chuyển xuống cuối hàng.
    await api
      .call('patch', `/activities/${saved[0].id}`, token, { name: 'Sửa' })
      .expect(200);
    const found: string[] = [];
    let page = await sync('?limit=2');
    for (;;) {
      expect(page.activities.length).toBeLessThanOrEqual(2);
      found.push(...page.activities.map((item) => item.id));
      if (!page.hasMore) break;
      page = await sync(`?limit=2&since=${page.revision}`);
    }
    expect(found).toEqual([...saved.slice(1), saved[0]].map(({ id }) => id));
  });
});
