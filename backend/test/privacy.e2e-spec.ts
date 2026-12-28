import { randomUUID } from 'node:crypto';
import request from 'supertest';
import { TestApp } from './test-app';
import { activity, line } from './tracks';

describe('riêng tư giữa hai tài khoản', () => {
  let api: TestApp;
  let owner: string;
  let stranger: string;

  beforeEach(async () => {
    api = await TestApp.start();
    owner = (await api.signUp()).accessToken;
    stranger = (await api.signUp('binh@example.com')).accessToken;
  });
  afterEach(() => api.stop());

  it('người lạ nhận 404 y như id không tồn tại', async () => {
    const body = activity(line({ toM: 1500 }));
    const [mine, deleted, missing] = [randomUUID(), randomUUID(), randomUUID()];
    for (const id of [mine, deleted]) {
      await api.call('put', `/activities/${id}`, owner, body).expect(200);
    }
    await api.call('delete', `/activities/${deleted}`, owner).expect(204);

    const probes = [
      ['get', '/track', undefined],
      ['get', '/efforts', undefined],
      ['patch', '', { name: 'Của tôi' }],
      ['delete', '', undefined],
    ] as const;
    for (const [method, suffix, change] of probes) {
      const ask = async (id: string) => {
        const path = `/activities/${id}${suffix}`;
        const { status, body } = await api.call(method, path, stranger, change);
        return { status, body };
      };
      const expected = await ask(missing);
      expect(expected.status).toBe(404);
      expect(await ask(mine)).toEqual(expected);
      expect(await ask(deleted)).toEqual(expected);
    }
    // Gửi đè lên id của người khác.
    for (const id of [mine, deleted]) {
      await api.call('put', `/activities/${id}`, stranger, body).expect(404);
    }
    const seen = await api.call('get', '/sync', stranger).expect(200);
    expect(seen.body.activities).toEqual([]);
    await api.call('get', `/activities/${mine}/track`, owner).expect(200);
  });

  it('mọi đường dẫn đều cần đăng nhập', async () => {
    const server = request(api.app.getHttpServer());
    const id = randomUUID();
    for (const response of [
      await server.put(`/v1/activities/${id}`).send({}),
      await server.patch(`/v1/activities/${id}`).send({}),
      await server.delete(`/v1/activities/${id}`),
      await server.get(`/v1/activities/${id}/track`),
      await server.get('/v1/sync'),
    ]) {
      expect(response.status).toBe(401);
      expect(response.body).toMatchObject({ code: 'unauthorized' });
    }
  });

  it('phần đường công khai không chứa 200 m quanh nhà', async () => {
    const id = randomUUID();
    const body = activity(line({ toM: 1500 }));
    await api.call('put', `/activities/${id}`, owner, body).expect(200);
    const [row] = await api.prisma.$queryRaw<{ start: number; end: number }[]>`
      SELECT ST_Distance(open_path, 'POINT(105.8 21)'::geography) AS start,
        ST_Length(open_path) AS end
      FROM activity_tracks`;
    expect(row.start).toBeGreaterThan(199);
    expect(row.end).toBeLessThan(1101);
    expect(row.end).toBeGreaterThan(1080);
  });

  it('xóa tài khoản thì xóa luôn buổi tập', async () => {
    const id = randomUUID();
    await api
      .call('put', `/activities/${id}`, owner, activity(line({ toM: 90 })))
      .expect(200);
    await api.me('delete', owner, { password: 'mat-khau-cua-an' }).expect(204);
    expect(await api.prisma.activity.count()).toBe(0);
  });
});
