import { randomUUID } from 'node:crypto';
import { BackgroundTasks } from '../src/common/background-tasks';
import { MatchWorker } from '../src/segments/match-worker';
import { EMAIL, PASSWORD, TestApp } from './test-app';
import { activity, line } from './tracks';

const wait = (ms: number) => new Promise((done) => setTimeout(done, ms));

describe('tính thành tích', () => {
  let api: TestApp;
  let token: string;

  beforeEach(async () => {
    api = await TestApp.start();
    token = (await api.signUp()).accessToken;
  });
  afterEach(() => api.stop());

  async function run(changes: object = {}, speed = 3, as = token) {
    const id = randomUUID();
    const body = activity(line({ toM: 1500, speed }), {
      ranked: true,
      ...changes,
    });
    await api.call('put', `/activities/${id}`, as, body).expect(200);
    return id;
  }
  async function segment(activityId: string, toM = 1000) {
    const id = randomUUID();
    const body = { id, activityId, name: 'Dốc cầu', fromM: 400, toM };
    await api.call('post', '/segments', token, body).expect(201);
    return id;
  }
  const effortsOf = async (id: string) =>
    (await api.call('get', `/activities/${id}/efforts`, token).expect(200))
      .body as { status: string; efforts: { elapsedS: number }[] };
  const setRanked = (id: string, ranked: boolean) =>
    api.call('patch', `/activities/${id}`, token, { ranked }).expect(200);
  const count = () => api.prisma.segmentEffort.count();
  /** Bỏ qua thời gian chờ tới lần thử sau. */
  // Lùi một giây: cột chỉ lưu tới mili giây nên `now()` có thể bị làm tròn lên.
  const skipWait = () =>
    api.prisma
      .$executeRaw`UPDATE match_jobs SET run_after = now() - interval '1 second'`;
  const breakTrack = (activityId: string) =>
    api.prisma.activityTrack.update({
      where: { activityId },
      data: { data: Buffer.from('hỏng') },
    });

  it('buổi mới được so với đoạn đã có', async () => {
    const segmentId = await segment(await run({ ranked: false }));
    await api.runJobs();
    const id = await run({}, 4);
    expect(await effortsOf(id)).toEqual({ status: 'pending', efforts: [] });
    await api.runJobs();
    expect(await effortsOf(id)).toEqual({
      status: 'done',
      efforts: [
        {
          segmentId,
          segmentName: 'Dốc cầu',
          elapsedS: 150,
          startedAt: expect.stringMatching(
            /^2026-12-28T23:01:(39|40)\.\d{3}Z$/,
          ),
        },
      ],
    });
  });

  it('đoạn mới tính cả các buổi đã có từ trước', async () => {
    const id = await run();
    await run({}, 4);
    await api.runJobs();
    expect(await count()).toBe(0);
    await segment(id);
    await api.runJobs();
    expect(await count()).toBe(2);
  });

  it('khác môn thì không so', async () => {
    await segment(await run({ ranked: false }));
    await run({ sport: 'hike' });
    await api.runJobs();
    expect(await count()).toBe(0);
  });

  it('bật xếp hạng sau khi lưu thì được tính', async () => {
    const id = await run({ ranked: false });
    await segment(id);
    await api.runJobs();
    expect(await effortsOf(id)).toEqual({ status: 'off', efforts: [] });
    await setRanked(id, true);
    expect((await effortsOf(id)).status).toBe('pending');
    await api.runJobs();
    expect((await effortsOf(id)).efforts).toHaveLength(1);
    // Bật lại hoặc đổi tên không tạo thêm việc.
    await setRanked(id, true);
    await api.call('patch', `/activities/${id}`, token, { name: 'Tên' });
    expect((await effortsOf(id)).status).toBe('done');
  });

  it('tắt xếp hạng hoặc xóa buổi: thành tích mất ngay', async () => {
    const [first, second] = [await run(), await run()];
    await segment(first);
    await api.runJobs();
    expect(await count()).toBe(2);
    await setRanked(first, false);
    expect(await count()).toBe(1);
    await api.call('delete', `/activities/${second}`, token).expect(204);
    expect(await count()).toBe(0);
    await api.call('get', `/activities/${second}/efforts`, token).expect(404);

    await setRanked(first, true);
    await setRanked(first, false);
    expect(await api.prisma.matchJob.count()).toBe(0);
  });

  it('tắt xếp hạng khi việc đang tính: không ghi thành tích', async () => {
    const id = await run();
    await segment(id);
    const worker = api.app.get(MatchWorker);
    const record = worker['record'].bind(worker);
    worker['record'] = async (...args) => {
      await setRanked(id, false);
      return record(...args);
    };
    await api.runJobs();
    expect(await count()).toBe(0);
    expect(await effortsOf(id)).toEqual({ status: 'off', efforts: [] });
  });

  it('làm lại cùng một việc không nhân đôi', async () => {
    const activityId = await run();
    const segmentId = await segment(activityId);
    await api.runJobs();
    await api.prisma.matchJob.createMany({
      data: [{ activityId }, { activityId }, { segmentId }],
    });
    await api.runJobs();
    expect(await count()).toBe(1);
  });

  it('hai bộ xử lý chạy song song: mỗi việc làm một lần', async () => {
    const first = await run();
    for (let i = 0; i < 5; i++) await run();
    await segment(first);
    await segment(first, 900);
    const work = async () => {
      const worker = new MatchWorker(api.prisma, api.app.get(BackgroundTasks));
      let done = 0;
      while (await worker.runOne()) done++;
      return done;
    };
    const [a, b] = await Promise.all([work(), work()]);
    expect(a + b).toBe(8);
    expect(a * b).toBeGreaterThan(0);
    expect(await count()).toBe(12);
  });

  it('lỗi thì thử lại, sau 5 lần báo failed', async () => {
    const id = await run();
    await breakTrack(id);
    await segment(await run({ ranked: false }));
    for (let attempt = 1; attempt <= 5; attempt++) {
      expect((await effortsOf(id)).status).toBe('pending');
      await skipWait();
      await api.runJobs();
    }
    expect((await effortsOf(id)).status).toBe('failed');
    const jobs = await api.prisma.matchJob.findMany({
      where: { activityId: id },
    });
    expect(jobs).toMatchObject([{ attempts: 5 }]);
    expect(jobs[0].lastError).toMatch(/^\w+( \w+)?$/);

    // Tắt rồi bật lại thì được thử từ đầu.
    await setRanked(id, false);
    await setRanked(id, true);
    expect((await effortsOf(id)).status).toBe('pending');
  });

  it('lần thử sau phải chờ', async () => {
    const id = await run();
    await segment(id);
    await breakTrack(id);
    await api.runJobs();
    const [waiting] = await api.prisma.$queryRaw<{ seconds: number }[]>`
      SELECT min(extract(epoch FROM run_after - now()))::float8 AS seconds
      FROM match_jobs`;
    expect(waiting.seconds).toBeGreaterThan(5);
    expect(waiting.seconds).toBeLessThanOrEqual(10);
  });

  it('một buổi hỏng không chặn buổi khác và việc khác', async () => {
    const broken = await run();
    const fine = await run();
    await segment(fine);
    await breakTrack(broken);
    await api.runJobs();
    expect((await effortsOf(fine)).efforts).toHaveLength(1);
  });

  it('máy chủ chết giữa chừng: hết 5 phút thì việc được làm lại', async () => {
    const id = await run();
    await segment(id);
    await api.prisma.$executeRaw`
      UPDATE match_jobs SET attempts = 1, run_after = now() + interval '5 minutes'`;
    await api.runJobs();
    expect(await count()).toBe(0);
    await skipWait();
    await api.runJobs();
    expect(await count()).toBe(1);
  });

  it('việc đang làm không bị bộ xử lý khác nhận', async () => {
    const id = await run();
    await segment(id);
    const worker = api.app.get(MatchWorker);
    const record = worker['record'].bind(worker);
    const taken: boolean[] = [];
    worker['record'] = async (...args) => {
      const other = new MatchWorker(api.prisma, api.app.get(BackgroundTasks));
      while (await other.runOne()) taken.push(true);
      taken.push(await other.runOne());
      return record(...args);
    };
    await worker.runOne();
    // Chỉ còn việc của đoạn đường, không có việc đang làm.
    expect(taken.filter(Boolean).length).toBeLessThanOrEqual(1);
    expect(await count()).toBe(1);
  });

  it('xóa tài khoản khi việc đang ghi: xóa được, không khóa chéo', async () => {
    const stranger = (await api.signUp('binh@example.com')).accessToken;
    const segmentId = await segment(await run({ ranked: false }));
    await api.runJobs();
    await run({}, 3, stranger);

    let work: Promise<boolean> | undefined;
    let removal: Promise<{ status: number }> | undefined;
    await api.prisma.$transaction(async (tx) => {
      // Giữ đoạn đường để bộ xử lý dừng lại giữa giao dịch ghi.
      await tx.$queryRaw`
        SELECT id FROM segments WHERE id = ${segmentId}::uuid FOR UPDATE`;
      work = api.app.get(MatchWorker).runOne();
      await wait(300);
      removal = api
        .me('delete', stranger, { password: PASSWORD })
        .then(({ status }) => ({ status }));
      await wait(300);
    });
    expect(await work).toBe(true);
    expect(await removal).toEqual({ status: 204 });
    expect(await count()).toBe(0);
    expect(await api.prisma.matchJob.count()).toBe(0);
    expect(await api.prisma.user.count({ where: { email: EMAIL } })).toBe(1);
  });

  it('người khác không xem được thành tích của buổi', async () => {
    const id = await run();
    const stranger = (await api.signUp('binh@example.com')).accessToken;
    const path = `/activities/${id}/efforts`;
    await api.call('get', path, stranger).expect(404);
    await api.call('get', path, 'sai').expect(401);
  });

  it('tự chạy khi có việc mới', async () => {
    const worker = new MatchWorker(api.prisma, api.app.get(BackgroundTasks));
    const id = await run();
    await segment(id);
    worker.wake();
    worker.wake();
    await api.app.get(BackgroundTasks).drain();
    expect((await effortsOf(id)).status).toBe('done');
    expect(await count()).toBe(1);
  });
});
