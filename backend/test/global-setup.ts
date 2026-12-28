import { execFileSync } from 'node:child_process';

export default function globalSetup(): void {
  const url =
    process.env.TEST_DATABASE_URL ??
    'postgresql://trien:trien@localhost:5433/trien_test';
  execFileSync(
    process.execPath,
    ['node_modules/prisma/build/index.js', 'migrate', 'deploy'],
    { env: { ...process.env, DATABASE_URL: url }, stdio: 'inherit' },
  );
}
