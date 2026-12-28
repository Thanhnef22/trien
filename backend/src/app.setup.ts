import type { NestExpressApplication } from '@nestjs/platform-express';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { json, type NextFunction, type Request, type Response } from 'express';
import helmet from 'helmet';
import { ApiErrorFilter } from './common/api-error.filter';
import { validationPipe } from './common/validation.pipe';
import { ENV } from './config/config.module';
import type { Env } from './config/env';

/** Cấu hình dùng chung cho máy chủ thật và bài kiểm thử. */
export function setupApp(app: NestExpressApplication): void {
  const env = app.get<Env>(ENV);
  app.setGlobalPrefix('v1');
  app.set('trust proxy', env.TRUST_PROXY_HOPS);
  app.use(helmet());
  // Phản hồi chứa token hoặc dữ liệu cá nhân: không nơi nào được lưu lại.
  app.use((_: Request, response: Response, next: NextFunction) => {
    response.setHeader('cache-control', 'no-store');
    next();
  });
  // Phải đứng trước bộ đọc chung. Giới hạn tính sau khi giải nén.
  app.use('/v1/activities', json({ limit: '10mb' }));
  app.useBodyParser('json', { limit: '100kb' });
  app.useGlobalPipes(validationPipe);
  app.useGlobalFilters(new ApiErrorFilter());
  app.enableShutdownHooks();

  if (env.NODE_ENV !== 'production') {
    const options = new DocumentBuilder()
      .setTitle('Triền API')
      .setVersion('1')
      .addBearerAuth()
      .build();
    SwaggerModule.setup('docs', app, () =>
      SwaggerModule.createDocument(app, options),
    );
  }
}
