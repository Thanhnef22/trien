import { randomUUID } from 'node:crypto';
import request from 'supertest';
import type { SegmentDetail } from '../src/segments/segments.service';
import type { Points } from '../src/track/track-data';
import { EMAIL, PASSWORD, TestApp } from './test-app';
import { activity, line } from './tracks';

const METRES_PER_DEGREE = 111_194.9266;

describe('đoạn đường', () => {
  let api: TestApp;
  let owner: string;
  let ownerId: string;

  beforeEach(async () => {
    api = await TestApp.start();
    const session = await api.signUp();
    owner = session.accessToken;
    ownerId = session.user.id;
  });
  afterEach(() => api.stop());

  const other = async () =>
    (await api.signUp('binh@example.com', PASSWORD, 'Trần Bình')).accessToken;

  async function run(points: Points = line({ toM: 1500 }), token = owner) {
    const id = randomUUID();
    await api
      .call('put', `/activities/${id}`, token, activity(points))
      .expect(200);
    return id;
  }
  const send = (body: object, token = owner) =>
    api.call('post', '/segments', token, body);
  const input = (activityId: string, changes: object = {}) => ({
    id: randomUUID(),
    activityId,
    name: 'Dốc cầu',
    fromM: 400,
    toM: 1000,
    ...changes,
  });
  const create = async (changes: object = {}) =>
    (await send(input(await run(), changes)).expect(201)).body as SegmentDetail;

  it('tạo đoạn từ buổi của mình', async () => {
    const body = input(await run());
    const { body: segment } = await send(body).expect(201);
    expect(segment).toEqual({
      id: body.id,
      name: 'Dốc cầu',
      sport: 'run',
      lengthM: expect.closeTo(600, 0),
      points: expect.any(Array),
      creatorName: 'Nguyễn An',
      canDelete: true,
      matching: true,
      leaderboard: [],
      me: null,
      myEfforts: [],
    });
    const [lat, lng, altitude] = segment.points[0];
    expect((lat - 21) * METRES_PER_DEGREE).toBeCloseTo(400, 0);
    expect([lng, altitude]).toEqual([105.8, 10]);
    const jobs = await api.prisma.matchJob.findMany();
    expect(jobs).toMatchObject([{ segmentId: body.id, activityId: null }]);
    const read = await api.call('get', `/segments/${body.id}`, owner);
    expect(read.body).toEqual(segment);
  });

  it('buổi của người khác, buổi đã xóa và buổi không có trả 404', async () => {
    const mine = await run();
    await send(input(mine), await other()).expect(404);
    await send(input(randomUUID())).expect(404);
    await api.call('delete', `/activities/${mine}`, owner).expect(204);
    await send(input(mine)).expect(404);
    expect(await api.prisma.segment.count()).toBe(0);
  });

  it('gửi lại cùng id trả đoạn cũ; id của người khác trả 404', async () => {
    const body = input(await run());
    const [first, second] = await Promise.all([send(body), send(body)]);
    expect([first.status, second.status]).toEqual([201, 201]);
    expect(second.body).toEqual(first.body);
    const changed = await send({ ...body, name: 'Tên khác' }).expect(201);
    expect(changed.body.name).toBe('Dốc cầu');
    expect(await api.prisma.matchJob.count()).toBe(1);

    const stranger = await other();
    const theirs = await run(undefined, stranger);
    await send({ ...body, activityId: theirs }, stranger).expect(404);
  });

  it('chạm vùng 200 m trả 409 dù app gửi lên', async () => {
    const id = await run();
    for (const range of [
      { fromM: 150, toM: 900 },
      { fromM: 500, toM: 1400 },
      { fromM: 0, toM: 1500 },
    ]) {
      const { body } = await send(input(id, range)).expect(409);
      expect(body.code).toBe('segment_out_of_range');
    }
    const short = await send(input(id, { fromM: 400, toM: 600 })).expect(409);
    expect(short.body.code).toBe('segment_length_invalid');
  });

  it('dữ liệu gửi lên phải hợp lệ', async () => {
    const id = await run();
    const invalid = async (changes: object, field: string) => {
      const { body } = await send(input(id, changes)).expect(400);
      expect(Object.keys(body.fields)).toEqual([field]);
    };
    await invalid({ name: '   ' }, 'name');
    await invalid({ name: 'a'.repeat(61) }, 'name');
    await invalid({ name: 'Dốc\ncầu' }, 'name');
    await invalid({ fromM: -1 }, 'fromM');
    await invalid({ toM: '900' }, 'toM');
    await invalid({ id: 'abc' }, 'id');
    await send(input(id, { name: ` ${'a'.repeat(60)} ` })).expect(201);
  });

  describe('tìm gần đây', () => {
    /** Đoạn bắt đầu cách vĩ độ 21 đúng [metres] về hướng bắc. */
    const addAt = (metres: number, name = String(metres)) =>
      api.prisma.$executeRaw`
        INSERT INTO segments (id, sport, name, length_m, points, start_point, end_point)
        VALUES (gen_random_uuid(), 'run', ${name}, 500, '[]',
          ST_Project('POINT(105.8 21)'::geography, ${metres}::float8, 0),
          ST_Project('POINT(105.8 21)'::geography, ${metres + 500}::float8, 0))`;
    const near = async (at: string) =>
      (
        (await api.call('get', `/segments?near=${at}`, owner).expect(200))
          .body as { segments: { name: string }[] }
      ).segments;

    it('trả đoạn trong 10 km, gần trước', async () => {
      await addAt(9900);
      await addAt(10_100);
      await addAt(50);
      const found = await near('21,105.8');
      expect(found.map(({ name }) => name)).toEqual(['50', '9900']);
      expect(found[0]).toEqual({
        id: expect.any(String),
        name: '50',
        sport: 'run',
        lengthM: 500,
        startLat: expect.closeTo(21.00045, 4),
        startLng: expect.closeTo(105.8, 6),
      });
    });

    it('tối đa 50 đoạn', async () => {
      for (let i = 0; i < 52; i++) await addAt(i * 10);
      const found = await near('21,105.8');
      expect(found).toHaveLength(50);
      expect(found[49].name).toBe('490');
    });

    it('làm tròn 2 chữ số trước khi dùng', async () => {
      await addAt(9900);
      // 21,0049 về phía nam sẽ thấy xa hơn 10 km nếu không làm tròn.
      expect(await near('20.9951,105.8049')).toHaveLength(1);
    });

    it('vị trí sai dạng trả 400', async () => {
      for (const at of ['', '21', '21,', '91,0', '0,181', 'a,b', '1,2,3']) {
        await api.call('get', `/segments?near=${at}`, owner).expect(400);
      }
      await api.call('get', '/segments', owner).expect(400);
    });
  });

  it('không trả id người tạo, email hay id buổi tập gốc', async () => {
    const activityId = await run();
    const { body } = await send(input(activityId)).expect(201);
    const stranger = await other();
    for (const path of [`/segments/${body.id}`, '/segments?near=21,105.8']) {
      const { text } = await api.call('get', path, stranger).expect(200);
      expect(text).toContain(body.id);
      for (const secret of [ownerId, EMAIL, activityId]) {
        expect(text).not.toContain(secret);
      }
    }
  });

  it('xóa: chỉ người tạo, và khi bảng chưa có ai khác', async () => {
    const { id } = await create();
    const path = `/segments/${id}`;
    const stranger = await other();
    const theirs = await run(undefined, stranger);
    const seen = await api.call('get', path, stranger).expect(200);
    expect(seen.body.canDelete).toBe(false);
    await api.call('delete', path, stranger).expect(404);

    const { userId } = await api.prisma.activity.findUniqueOrThrow({
      where: { id: theirs },
    });
    await api.prisma.segmentEffort.create({
      data: {
        segmentId: id,
        activityId: theirs,
        userId,
        startedAt: new Date(0),
        finishedAt: new Date(200_000),
        elapsedS: 200,
      },
    });
    const { body } = await api.call('delete', path, owner).expect(409);
    expect(body.code).toBe('segment_in_use');
    expect((await api.call('get', path, owner)).body.canDelete).toBe(false);

    await api.prisma.segmentEffort.updateMany({ data: { userId: ownerId } });
    await api.call('delete', path, owner).expect(204);
    await api.call('get', path, owner).expect(404);
    await api.call('delete', path, owner).expect(404);
  });

  it('xóa tài khoản: đoạn còn, không hiện tên, không ai xóa được', async () => {
    const { id } = await create();
    const stranger = await other();
    await api.me('delete', owner, { password: PASSWORD }).expect(204);
    const { body } = await api
      .call('get', `/segments/${id}`, stranger)
      .expect(200);
    expect(body).toMatchObject({ creatorName: null, canDelete: false });
    await api.call('delete', `/segments/${id}`, stranger).expect(404);
  });

  it('tạo tối đa 10 đoạn mỗi 15 phút', async () => {
    const activityId = await run();
    for (let i = 0; i < 10; i++) await send(input(activityId)).expect(201);
    await send(input(activityId)).expect(429);
    const stranger = await other();
    await send(input(await run(undefined, stranger)), stranger).expect(201);
  });

  it('mọi đường dẫn đều cần đăng nhập', async () => {
    const server = request(api.app.getHttpServer());
    const path = `/v1/segments/${randomUUID()}`;
    await server.post('/v1/segments').send({}).expect(401);
    await server.get('/v1/segments?near=21,105.8').expect(401);
    await server.get(path).expect(401);
    await server.delete(path).expect(401);
  });
});
