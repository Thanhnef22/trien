/**
 * Dữ liệu mẫu và số đo tốc độ:
 *   npm run seed:demo               tạo lại dữ liệu rồi đo
 *   npm run seed:demo -- --measure  chỉ đo trên dữ liệu đang có
 * Mọi đường chạy sinh bằng công thức, không lấy của ai. Lệnh xóa dữ liệu cũ
 * nên chỉ chạy trên database có tên kết thúc bằng "_demo".
 */
import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import type { AddressInfo } from 'node:net';
import { performance } from 'node:perf_hooks';
import { NestFactory } from '@nestjs/core';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { ActivitiesService } from '../src/activities/activities.service';
import { AppModule } from '../src/app.module';
import { setupApp } from '../src/app.setup';
import { hashPassword } from '../src/auth/password';
import { SessionService } from '../src/auth/session.service';
import { PrismaService } from '../src/database/prisma.service';
import { candidatesSql, MatchWorker } from '../src/segments/match-worker';
import { SegmentsService } from '../src/segments/segments.service';
import { gaussian, pathOf, Run } from '../test/runs';

const USERS = 200;
const RUNS_PER_USER = 25;
const ROUTES = 40;
const ROUTE_M = 5_000;
/** Mật khẩu chung của demo001@example.com đến demo200@example.com. */
const PASSWORD = 'trien-demo-2026';
const DAY_MS = 86_400_000;

const url =
  process.env.DEMO_DATABASE_URL ??
  'postgresql://trien:trien@localhost:5433/trien_demo';
if (!new URL(url).pathname.endsWith('_demo')) {
  throw new Error('DEMO_DATABASE_URL phải trỏ tới database có tên "..._demo"');
}
Object.assign(process.env, {
  NODE_ENV: 'development',
  DATABASE_URL: url,
  AUTH_SECRET: 'demo-secret-demo-secret-demo-secret',
  // Cổng không có máy chủ: không bao giờ gửi thư thật.
  SMTP_URL: 'smtp://127.0.0.1:1',
  MAIL_FROM: 'Triền <no-reply@example.com>',
});

const normal = gaussian(7);
/** Số nguyên từ 0 đến `count - 1`, lần nào chạy cũng giống nhau. */
const pick = (count: number) => Math.floor(Math.abs(normal()) * 1e6) % count;

const routes = Array.from({ length: ROUTES }, (_, i) => ({
  path: pathOf((s) => i + Math.sin(s / 400 + i), 0, ROUTE_M),
  // Rải trên ô 8 × 5, cách nhau khoảng 2 km.
  lat: Math.floor(i / 8) * 0.02,
  lng: (i % 8) * 0.02,
}));

function activityOn(route: (typeof routes)[number], speed: number) {
  const { points } = new Run(route.path, 5, normal).go(0, ROUTE_M, speed);
  const shiftMs = (1 + pick(365)) * DAY_MS;
  return {
    sport: 'run' as const,
    name: 'Buổi chạy mẫu',
    ascentM: 30,
    imported: false,
    ranked: true,
    legs: [
      [points[0].timeMs - shiftMs, points[points.length - 1].timeMs - shiftMs],
    ] as [number, number][],
    points: points.map(
      (p, i): [number, number, number, number, number, number] => [
        0,
        p.lat + route.lat,
        p.lng + route.lng,
        20 + 12 * Math.sin((i * speed) / 300),
        5,
        p.timeMs - shiftMs,
      ],
    ),
  };
}

async function seed(app: NestExpressApplication): Promise<void> {
  const prisma = app.get(PrismaService);
  const worker = app.get(MatchWorker);
  await prisma.user.deleteMany();
  await prisma.segment.deleteMany();

  const passwordHash = await hashPassword(PASSWORD);
  const [family, given] = [
    ['Nguyễn', 'Trần', 'Lê', 'Phạm', 'Hoàng', 'Vũ', 'Đặng', 'Bùi', 'Đỗ', 'Ngô'],
    [
      'An',
      'Bình',
      'Chi',
      'Dũng',
      'Giang',
      'Hà',
      'Khánh',
      'Linh',
      'Minh',
      'Phúc',
    ],
  ];
  const users = Array.from({ length: USERS }, (_, i) => ({
    id: randomUUID(),
    email: `demo${String(i + 1).padStart(3, '0')}@example.com`,
    displayName: `${family[i % 10]} ${given[Math.floor(i / 10) % 10]} ${i + 1}`,
    passwordHash,
    emailVerifiedAt: new Date(),
  }));
  await prisma.user.createMany({ data: users });

  /** Buổi đầu tiên của mỗi tuyến, dùng để cắt ra một đoạn. */
  const first = new Map<number, { userId: string; activityId: string }>();
  const waiting = [...users.entries()];
  const saveAll = async () => {
    for (let next = waiting.pop(); next; next = waiting.pop()) {
      const [index, { id: userId }] = next;
      for (let i = 0; i < RUNS_PER_USER; i++) {
        // Mỗi tuyến chắc chắn có người chạy.
        const route = i === 0 ? index % ROUTES : pick(ROUTES);
        const activityId = randomUUID();
        await app
          .get(ActivitiesService)
          .save(
            userId,
            activityId,
            activityOn(routes[route], 2.5 + pick(20) / 10),
          );
        first.set(route, first.get(route) ?? { userId, activityId });
      }
    }
  };
  await Promise.all(Array.from({ length: 8 }, saveAll));
  // Chưa có đoạn nào nên các việc này không có gì để so.
  await prisma.matchJob.deleteMany();

  for (const [route, { userId, activityId }] of first) {
    await app.get(SegmentsService).create(userId, {
      id: randomUUID(),
      activityId,
      name: `Đoạn mẫu ${route + 1}`,
      fromM: 1_000,
      toM: 1_600 + (route % 5) * 500,
    });
  }
  while (await worker.runOne());
  await prisma.$executeRaw`ANALYZE`;
}

async function measure(app: NestExpressApplication): Promise<void> {
  const prisma = app.get(PrismaService);
  const worker = app.get(MatchWorker);
  await app.listen(0, '127.0.0.1');
  const { port } = app.getHttpServer().address() as AddressInfo;
  const activities = await prisma.activity.findMany({
    where: { ranked: true },
    select: { id: true, userId: true },
    orderBy: { id: 'asc' },
    take: 200,
  });
  const segments = await prisma.segment.findMany({ select: { id: true } });
  if (activities.length === 0 || segments.length === 0) {
    throw new Error('Chưa có dữ liệu mẫu. Hãy chạy: npm run seed:demo');
  }
  const viewer = await prisma.user.findUniqueOrThrow({
    where: { id: activities[0].userId },
  });
  const { accessToken } = await app.get(SessionService).open(viewer, prisma);
  const call = async (path: string) => {
    const response = await fetch(`http://127.0.0.1:${port}/v1${path}`, {
      headers: { authorization: `Bearer ${accessToken}` },
    });
    if (!response.ok) throw new Error(`${path}: ${response.status}`);
    await response.arrayBuffer();
  };

  const times: Record<string, number[]> = {};
  const time = async (name: string, action: () => Promise<unknown>) => {
    const start = performance.now();
    await action();
    (times[name] ??= []).push(performance.now() - start);
  };
  const runJob = async () => {
    if (!(await worker.runOne())) throw new Error('Không có việc so khớp');
  };

  for (let i = 0; i < 220; i++) {
    await time('GET /segments/{id}', () =>
      call(`/segments/${segments[i % segments.length].id}`),
    );
    const { lat, lng } = routes[i % ROUTES];
    await time('GET /segments?near=', () =>
      call(
        `/segments?near=${(21 + lat).toFixed(2)},${(105.8 + lng).toFixed(2)}`,
      ),
    );
  }
  for (const { id } of activities) {
    await prisma.matchJob.create({ data: { activityId: id } });
    await time('So khớp một buổi với mọi đoạn', runJob);
  }
  const added: string[] = [];
  for (const { id, userId } of activities.slice(0, 30)) {
    const segmentId = randomUUID();
    added.push(segmentId);
    await time('Tạo đoạn mới', () =>
      app.get(SegmentsService).create(userId, {
        id: segmentId,
        activityId: id,
        name: 'Đoạn để đo',
        fromM: 1_000,
        toM: 2_500,
      }),
    );
    await time('So đoạn mới với mọi buổi đã có (chạy nền)', runJob);
  }
  await prisma.segment.deleteMany({ where: { id: { in: added } } });

  const jobs = await prisma.matchJob.count();
  if (jobs > 0) throw new Error(`Còn ${jobs} việc so khớp bị lỗi`);
  const [activityCount, effortCount] = await Promise.all([
    prisma.activity.count(),
    prisma.segmentEffort.count(),
  ]);
  console.log(
    `\n${activityCount} buổi, ${segments.length} đoạn, ${effortCount} thành tích`,
  );
  console.table(
    Object.fromEntries(
      Object.entries(times).map(([name, all]) => {
        // Bỏ 10% số lần đầu vì máy chủ còn đang khởi động.
        const sorted = all.slice(all.length / 10).sort((a, b) => a - b);
        const at = (part: number) =>
          Number(sorted[Math.floor((sorted.length - 1) * part)].toFixed(1));
        return [
          name,
          {
            'số lần': sorted.length,
            'giữa (ms)': at(0.5),
            'p95 (ms)': at(0.95),
          },
        ];
      }),
    ),
  );

  for (const job of [
    { activityId: activities[0].id, segmentId: null },
    { activityId: null, segmentId: segments[0].id },
  ]) {
    const plan = await prisma.$queryRaw<{ 'QUERY PLAN': string }[]>`
      EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF) ${candidatesSql(job)}`;
    console.log(
      job.activityId ? '\nMột buổi, mọi đoạn' : '\nMột đoạn, mọi buổi',
    );
    console.log(plan.map((row) => row['QUERY PLAN']).join('\n'));
  }
}

async function main(): Promise<void> {
  // Tự tạo database nếu chưa có.
  execFileSync(
    process.execPath,
    ['node_modules/prisma/build/index.js', 'migrate', 'deploy'],
    { env: process.env, stdio: 'inherit' },
  );
  const app = await NestFactory.create<NestExpressApplication>(AppModule, {
    logger: ['error', 'warn'],
  });
  setupApp(app);
  // Kịch bản tự gọi runOne() để đo từng việc.
  app.get(MatchWorker).wake = () => undefined;
  await app.init();
  try {
    if (!process.argv.includes('--measure')) {
      const start = performance.now();
      await seed(app);
      console.log(
        `Tạo dữ liệu mất ${Math.round((performance.now() - start) / 1000)} giây`,
      );
    }
    await measure(app);
  } finally {
    await app.close();
  }
}

void main();
