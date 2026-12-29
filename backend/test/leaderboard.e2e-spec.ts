import { randomUUID } from 'node:crypto';
import type { MyRecord } from '../src/segments/leaderboard';
import type { SegmentDetail } from '../src/segments/segments.service';
import { PASSWORD, TestApp } from './test-app';
import { activity, line, START_MS } from './tracks';

describe('bảng xếp hạng', () => {
  let api: TestApp;
  let an: string;
  let binh: string;
  let segmentId: string;

  beforeEach(async () => {
    api = await TestApp.start();
    an = (await api.signUp()).accessToken;
    binh = (await api.signUp('binh@example.com', PASSWORD, 'Trần Bình'))
      .accessToken;
    segmentId = randomUUID();
    const activityId = await run(an, 3, { ranked: false });
    const body = { id: segmentId, activityId, name: 'Dốc cầu' };
    await api
      .call('post', '/segments', an, { ...body, fromM: 400, toM: 1000 })
      .expect(201);
    await api.runJobs();
  });
  afterEach(() => api.stop());

  async function run(
    token: string,
    speed: number,
    changes: object = {},
    startMs = START_MS,
  ) {
    const id = randomUUID();
    const points = line({ toM: 1500, speed, startMs });
    const body = activity(points, { ranked: true, ...changes });
    await api.call('put', `/activities/${id}`, token, body).expect(200);
    await api.runJobs();
    return id;
  }
  const see = async (token: string) =>
    (await api.call('get', `/segments/${segmentId}`, token).expect(200))
      .body as SegmentDetail;

  it('hai người chạy cùng đoạn thấy đúng thứ hạng của nhau', async () => {
    const mine = await run(an, 3);
    await run(binh, 4);
    const seen = await see(an);
    const date = '2026-12-29';
    expect(seen.matching).toBe(false);
    expect(seen.leaderboard).toEqual([
      { place: 1, name: 'Trần Bình', isMe: false, elapsedS: 150, date },
      { place: 2, name: 'Nguyễn An', isMe: true, elapsedS: 200, date },
    ]);
    expect(seen.me).toEqual({ place: 2, elapsedS: 200, date });
    expect(seen.myEfforts).toEqual([{ activityId: mine, elapsedS: 200, date }]);
    expect(seen.canDelete).toBe(false);
    expect((await see(binh)).me).toEqual({ place: 1, elapsedS: 150, date });
  });

  it('kỷ lục của tôi: lần nhanh nhất trên mỗi đoạn, không lẫn người khác', async () => {
    const records = async (token: string) =>
      (await api.call('get', '/segments/records', token).expect(200)).body
        .records as MyRecord[];
    expect(await records(an)).toEqual([]);
    await run(an, 3);
    const day = 86_400_000;
    const best = await run(an, 4, {}, START_MS + day);
    await run(an, 3, {}, START_MS + 2 * day);
    await run(binh, 5);
    const [record, ...others] = await records(an);
    expect(others).toEqual([]);
    expect(record).toMatchObject({
      id: segmentId,
      name: 'Dốc cầu',
      sport: 'run',
      activityId: best,
      elapsedS: 150,
    });
    expect(record.points).toEqual((await see(an)).points);
    // Vạch đầu ở 400 m, chạy 4 m/s.
    expect(Date.parse(record.startedAt)).toBeCloseTo(
      START_MS + day + 100_000,
      -4,
    );
    expect(Date.parse(record.finishedAt)).toBeCloseTo(
      START_MS + day + 250_000,
      -4,
    );
    await api
      .call('patch', `/activities/${best}`, an, { ranked: false })
      .expect(200);
    expect((await records(an))[0].elapsedS).toBe(200);
  });

  it('buổi chưa bật xếp hạng không lên bảng; tắt thì rời bảng', async () => {
    const id = await run(an, 3, { ranked: false });
    expect(await see(an)).toMatchObject({ leaderboard: [], me: null });
    const setRanked = (ranked: boolean) =>
      api.call('patch', `/activities/${id}`, an, { ranked }).expect(200);
    await setRanked(true);
    await api.runJobs();
    expect((await see(an)).leaderboard).toHaveLength(1);
    await setRanked(false);
    expect((await see(an)).leaderboard).toEqual([]);
  });

  it('mỗi người một dòng, lấy lần tốt nhất; bằng nhau thì ai đạt trước đứng trên', async () => {
    const day = 86_400_000;
    await run(an, 3);
    await run(an, 4, {}, START_MS + day);
    await run(an, 3, {}, START_MS + 2 * day);
    await run(binh, 4, {}, START_MS + 3 * day);
    const { leaderboard, myEfforts } = await see(an);
    expect(leaderboard).toMatchObject([
      { place: 1, name: 'Nguyễn An', elapsedS: 150, date: '2026-12-30' },
      { place: 2, name: 'Trần Bình', elapsedS: 150, date: '2027-01-01' },
    ]);
    // Mới nhất trước, chỉ của mình.
    expect(myEfforts.map(({ elapsedS }) => elapsedS)).toEqual([200, 150, 200]);
  });

  it('người hạng 60 thấy 50 người đầu và hạng của mình', async () => {
    const people = Array.from({ length: 59 }, (_, i) => ({
      userId: randomUUID(),
      activityId: randomUUID(),
      elapsedS: 100 + (58 - i),
    }));
    await api.prisma.user.createMany({
      data: people.map(({ userId }, i) => ({
        id: userId,
        email: `nguoi${i}@example.com`,
        passwordHash: '',
        displayName: `Người ${i}`,
      })),
    });
    const at = new Date(START_MS);
    await api.prisma.activity.createMany({
      data: people.map(({ userId, activityId }) => ({
        id: activityId,
        userId,
        sport: 'run' as const,
        name: '',
        startedAt: at,
        endedAt: at,
        distanceM: 0,
        ascentM: 0,
        movingMs: 0,
        imported: false,
        ranked: true,
        revision: 1,
      })),
    });
    await api.prisma.segmentEffort.createMany({
      data: people.map((person) => ({
        ...person,
        segmentId,
        startedAt: at,
        finishedAt: at,
      })),
    });
    await run(an, 3);
    const seen = await see(an);
    expect(seen.leaderboard).toHaveLength(50);
    expect(seen.leaderboard[0]).toMatchObject({ name: 'Người 58', place: 1 });
    expect(seen.leaderboard.some(({ isMe }) => isMe)).toBe(false);
    expect(seen.me).toMatchObject({ place: 60, elapsedS: 200 });
    expect((await see(binh)).me).toBeNull();
  });

  it('chỉ giữ 20 lần gần nhất của mình', async () => {
    const id = await run(an, 3);
    const { userId } = await api.prisma.activity.findUniqueOrThrow({
      where: { id },
    });
    await api.prisma.segmentEffort.createMany({
      data: Array.from({ length: 25 }, (_, i) => ({
        segmentId,
        activityId: id,
        userId,
        elapsedS: 300 + i,
        startedAt: new Date(START_MS - (i + 1) * 1000),
        finishedAt: new Date(START_MS),
      })),
    });
    const { myEfforts } = await see(an);
    expect(myEfforts).toHaveLength(20);
    expect(myEfforts[0].elapsedS).toBe(200);
  });

  it('bảng chỉ có tên, thành tích, ngày', async () => {
    const theirs = await run(binh, 4);
    const { text } = await api.call('get', `/segments/${segmentId}`, an);
    const [row] = (JSON.parse(text) as SegmentDetail).leaderboard;
    const fields = ['date', 'elapsedS', 'isMe', 'name', 'place'];
    expect(Object.keys(row).sort()).toEqual(fields);
    const { userId } = await api.prisma.activity.findUniqueOrThrow({
      where: { id: theirs },
    });
    for (const secret of [theirs, userId, 'binh@example.com']) {
      expect(text).not.toContain(secret);
    }
  });

  it('ngày theo giờ Việt Nam', async () => {
    // 23:30 ngày 28 ở Việt Nam là 16:30 giờ UTC.
    await run(an, 3, {}, Date.UTC(2026, 11, 28, 16, 30));
    // 00:10 ngày 29 ở Việt Nam vẫn là ngày 28 theo UTC.
    await run(binh, 3, {}, Date.UTC(2026, 11, 28, 17, 10));
    const { leaderboard } = await see(an);
    expect(leaderboard.map(({ date }) => date)).toEqual([
      '2026-12-28',
      '2026-12-29',
    ]);
  });

  it('đổi tên hiển thị thì bảng đổi theo', async () => {
    await run(binh, 4);
    await api.me('patch', binh, { displayName: 'Bình Chạy' }).expect(200);
    expect((await see(an)).leaderboard[0].name).toBe('Bình Chạy');
  });

  it('xóa tài khoản thì rời bảng', async () => {
    await run(binh, 4);
    await run(an, 3);
    await api.me('delete', binh, { password: PASSWORD }).expect(204);
    const seen = await see(an);
    expect(seen.leaderboard).toMatchObject([{ place: 1, isMe: true }]);
    expect(seen.canDelete).toBe(true);
  });
});
