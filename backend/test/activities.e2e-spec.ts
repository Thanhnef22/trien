import { randomUUID } from 'node:crypto';
import { gzipSync } from 'node:zlib';
import { Logger } from '@nestjs/common';
import request from 'supertest';
import type { ActivityRecord } from '../src/activities/activity';
import type { Points } from '../src/track/track-data';
import { TestApp } from './test-app';
import { activity, line, START_MS } from './tracks';

describe('buổi tập', () => {
  let api: TestApp;
  let token: string;

  beforeEach(async () => {
    api = await TestApp.start();
    token = (await api.signUp()).accessToken;
  });
  afterEach(() => api.stop());

  const put = (id: string, body: object) =>
    api.call('put', `/activities/${id}`, token, body);
  const save = async (body: object, id: string = randomUUID()) =>
    (await put(id, body).expect(200)).body as ActivityRecord;

  it('lưu buổi tập và tự tính quãng đường', async () => {
    const id = randomUUID();
    const saved = await save(
      activity(line({ toM: 999 }), { distanceM: 999_999 }),
      id,
    );
    expect(saved).toEqual({
      id,
      sport: 'run',
      name: 'Chạy buổi sáng',
      startedAt: new Date(START_MS).toISOString(),
      endedAt: new Date(START_MS + 333_000).toISOString(),
      distanceM: expect.closeTo(996, 0),
      ascentM: 12.5,
      movingMs: 333_000,
      imported: false,
      ranked: false,
      revision: 1,
      deletedAt: null,
    });
  });

  it('không tính lúc tạm dừng vào thời gian vận động', async () => {
    const saved = await save(
      activity([
        ...line({ toM: 300 }),
        ...line({
          fromM: 300,
          toM: 600,
          leg: 1,
          startMs: START_MS + 500_000,
        }),
      ]),
    );
    expect(saved.movingMs).toBe(200_000);
    expect(Date.parse(saved.endedAt) - START_MS).toBe(600_000);
  });

  it('gửi lại cùng buổi trả bản hiện tại, không tạo bản thứ hai', async () => {
    const body = activity(line({ toM: 600 }));
    const { id } = await save(body);
    const renamed = await api
      .call('patch', `/activities/${id}`, token, { name: 'Tên mới' })
      .expect(200);
    expect(await save(body, id)).toEqual(renamed.body);
    expect(await api.prisma.activity.count()).toBe(1);
  });

  it('gửi song song cùng một buổi vẫn chỉ có một bản', async () => {
    const id = randomUUID();
    const body = activity(line({ toM: 600 }));
    const saved = await Promise.all([save(body, id), save(body, id)]);
    expect(saved[0]).toEqual(saved[1]);
  });

  it('sửa tên không làm đổi ranked, và ngược lại', async () => {
    const { id } = await save(activity(line({ toM: 600 })));
    const edit = async (changes: object) =>
      (await api.call('patch', `/activities/${id}`, token, changes).expect(200))
        .body as ActivityRecord;
    const ranked = await edit({ ranked: true });
    expect(ranked).toMatchObject({ name: 'Chạy buổi sáng', ranked: true });
    const renamed = await edit({ name: '  Đê sông Hồng ' });
    expect(renamed).toMatchObject({ name: 'Đê sông Hồng', ranked: true });
    expect(renamed.revision).toBeGreaterThan(ranked.revision);
    for (const bad of [{}, { name: ' ' }, { name: 'a'.repeat(301) }]) {
      const response = await api.call('patch', `/activities/${id}`, token, bad);
      expect(response.status).toBe(400);
    }
  });

  it('buổi GPX không bật xếp hạng được', async () => {
    const points = line({ toM: 600 });
    const ranked = await put(
      randomUUID(),
      activity(points, { imported: true, ranked: true }),
    );
    expect(ranked.status).toBe(400);
    expect(ranked.body).toMatchObject({
      code: 'validation_failed',
      fields: { ranked: 'custom' },
    });
    const { id } = await save(activity(points, { imported: true }));
    const response = await api.call('patch', `/activities/${id}`, token, {
      ranked: true,
    });
    expect(response.status).toBe(409);
    expect(response.body).toMatchObject({ code: 'imported_not_rankable' });
  });

  it('xóa thì mất đường đi, còn dấu xóa cho máy khác', async () => {
    const body = activity(line({ toM: 600 }));
    const { id } = await save(body);
    const path = `/activities/${id}`;
    await api.call('delete', path, token).expect(204);
    await api.call('delete', path, token).expect(204);

    expect(
      await api.prisma.$queryRaw`SELECT activity_id FROM activity_tracks`,
    ).toEqual([]);
    const page = await api.call('get', '/sync', token).expect(200);
    expect(page.body.activities).toEqual([
      expect.objectContaining({
        id,
        name: '',
        distanceM: 0,
        ranked: false,
        deletedAt: expect.any(String),
      }),
    ]);
    await api.call('get', `${path}/track`, token).expect(404);

    // PUT sau khi xóa: máy khác gửi muộn không được làm buổi tập sống lại.
    for (const response of [
      await put(id, body),
      await api.call('patch', path, token, { name: 'x' }),
    ]) {
      expect(response.status).toBe(409);
      expect(response.body).toMatchObject({ code: 'record_deleted' });
    }
  });

  it('GET track trả lại đúng dữ liệu đã gửi', async () => {
    const { legs, points, ...rest } = activity(line({ toM: 600 }));
    points[3][3] = null;
    const { id } = await save({ legs, points, ...rest });
    const response = await api
      .call('get', `/activities/${id}/track`, token)
      .expect(200);
    expect(response.headers['content-encoding']).toBe('gzip');
    expect(response.body).toEqual({ legs, points });
  });

  it('điểm lùi thời gian và sai số null vẫn được nhận', async () => {
    const points = line({ toM: 999 });
    points[10][4] = null;
    points.splice(50, 0, points[20]);
    expect((await save(activity(points))).distanceM).toBeCloseTo(999, 0);
  });

  it('nhận buổi không có điểm nào', async () => {
    const saved = await save(
      activity([], { legs: [[START_MS, START_MS + 60_000]] }),
    );
    expect(saved).toMatchObject({ distanceM: 0, movingMs: 60_000 });
  });

  it('đủ 50.000 điểm thì nhận, 50.001 thì từ chối', async () => {
    const points: Points = Array.from({ length: 50_001 }, (_, i) => [
      0,
      21 + i * 2.7e-5,
      105.8,
      10,
      5,
      START_MS + i * 1000,
    ]);
    const send = (count: number) =>
      put(randomUUID(), activity(points.slice(0, count)));
    expect((await send(50_000)).status).toBe(200);
    const tooMany = await send(50_001);
    expect(tooMany.status).toBe(400);
    expect(tooMany.body.fields).toEqual({ points: 'too_big' });
  });

  it('nhận dữ liệu nén gzip, bung ra hơn 10 MB thì trả 413', async () => {
    const send = (id: string, json: string) =>
      request(api.app.getHttpServer())
        .put(`/v1/activities/${id}`)
        .set('authorization', `Bearer ${token}`)
        .set('content-type', 'application/json')
        .set('content-encoding', 'gzip')
        .serialize((body) => body as unknown as string)
        .send(gzipSync(json));
    const body = JSON.stringify(activity(line({ toM: 600 })));
    expect((await send(randomUUID(), body)).status).toBe(200);

    const bomb = `{"name":"${'x'.repeat(11 * 1024 * 1024)}"}`;
    expect(gzipSync(bomb).length).toBeLessThan(100_000);
    const response = await send(randomUUID(), bomb);
    expect(response.status).toBe(413);
    expect(response.body).toMatchObject({ code: 'payload_too_large' });
  });

  it('nhật ký máy chủ không có tọa độ khi database lỗi', async () => {
    const log = vi.spyOn(Logger.prototype, 'error');
    await api.prisma.$executeRaw`ALTER TABLE activity_tracks RENAME TO hidden`;
    try {
      const name = 'Tên riêng tư';
      const response = await put(
        randomUUID(),
        activity(line({ toM: 600 }), { name }),
      );
      expect(response.status).toBe(500);
      expect(log).toHaveBeenCalled();
      const written = JSON.stringify([log.mock.calls, response.body]);
      expect(written).not.toMatch(/21\.0|105\.8/);
      expect(written).not.toContain(name);
    } finally {
      await api.prisma
        .$executeRaw`ALTER TABLE hidden RENAME TO activity_tracks`;
      log.mockRestore();
    }
  });
});
