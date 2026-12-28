import type { NestExpressApplication } from '@nestjs/platform-express';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { AppModule } from '../src/app.module';
import { setupApp } from '../src/app.setup';
import type { SessionTokens } from '../src/auth/session.service';
import { BackgroundTasks } from '../src/common/background-tasks';
import { PrismaService } from '../src/database/prisma.service';
import type { EmailCodePurpose } from '../src/generated/prisma/client';
import { MailService } from '../src/mail/mail.service';
import { MatchWorker } from '../src/segments/match-worker';

export const EMAIL = 'an@example.com';
export const PASSWORD = 'mat-khau-cua-an';

export interface SentMail {
  to: string;
  kind: EmailCodePurpose | 'already-registered';
  code?: string;
}

class MailCapture {
  readonly sent: SentMail[] = [];

  async sendCode(to: string, kind: EmailCodePurpose, code: string) {
    this.sent.push({ to, kind, code });
  }

  async sendAlreadyRegistered(to: string) {
    this.sent.push({ to, kind: 'already-registered' });
  }
}

/** API đầy đủ trên database trống, chỉ thay phần gửi thư. */
export class TestApp {
  private constructor(
    readonly app: NestExpressApplication,
    private readonly mail: MailCapture,
  ) {}

  static async start(): Promise<TestApp> {
    const mail = new MailCapture();
    const module = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(MailService)
      .useValue(mail)
      .compile();
    const app = module.createNestApplication<NestExpressApplication>({
      logger: false,
    });
    setupApp(app);
    // Test tự gọi runJobs() để kết quả luôn giống nhau.
    app.get(MatchWorker).wake = () => undefined;
    await app.init();
    const prisma = app.get(PrismaService);
    await prisma.user.deleteMany();
    // Đoạn đường còn lại sau khi xóa tài khoản, nên phải xóa riêng.
    await prisma.segment.deleteMany();
    return new TestApp(app, mail);
  }

  get prisma(): PrismaService {
    return this.app.get(PrismaService);
  }

  /** Làm hết các việc so khớp đang chờ. */
  async runJobs(): Promise<void> {
    while (await this.app.get(MatchWorker).runOne());
  }

  stop(): Promise<void> {
    return this.app.close();
  }

  post(path: string, body: object = {}) {
    return request(this.app.getHttpServer()).post(`/v1${path}`).send(body);
  }

  me(method: 'get' | 'patch' | 'delete', token: string, body?: object) {
    return this.call(method, '/me', token, body);
  }

  /** Gọi API với tư cách người giữ `token`. */
  call(
    method: 'get' | 'put' | 'post' | 'patch' | 'delete',
    path: string,
    token: string,
    body?: object,
  ) {
    return request(this.app.getHttpServer())
      [method](`/v1${path}`)
      .set('authorization', `Bearer ${token}`)
      .send(body);
  }

  /** Thư đã gửi, sau khi mọi việc chạy nền xong. */
  async mails(): Promise<SentMail[]> {
    await this.app.get(BackgroundTasks).drain();
    return this.mail.sent;
  }

  async lastCode(kind: EmailCodePurpose, to = EMAIL): Promise<string> {
    const mails = await this.mails();
    const mail = mails.findLast((item) => item.kind === kind && item.to === to);
    if (!mail?.code) throw new Error(`Chưa gửi mã ${kind}`);
    return mail.code;
  }

  /** Bỏ qua thời gian chờ 60 giây giữa hai lần gửi mã. */
  async skipCooldown(): Promise<void> {
    await this.prisma.emailCode.updateMany({
      data: { createdAt: new Date(Date.now() - 61_000) },
    });
  }

  async register(
    email = EMAIL,
    password = PASSWORD,
    displayName = 'Nguyễn An',
  ) {
    await this.post('/auth/register', { email, password, displayName }).expect(
      204,
    );
  }

  async signUp(
    email = EMAIL,
    password = PASSWORD,
    displayName?: string,
  ): Promise<SessionTokens> {
    await this.register(email, password, displayName);
    const code = await this.lastCode('verify', email);
    const response = await this.post('/auth/verify-email', {
      email,
      password,
      code,
    }).expect(200);
    return response.body as SessionTokens;
  }

  login(email = EMAIL, password = PASSWORD) {
    return this.post('/auth/login', { email, password });
  }
}

/** Một mã 6 số chắc chắn khác mã đúng. */
export const wrongCode = (code: string): string =>
  code === '000000' ? '000001' : '000000';
