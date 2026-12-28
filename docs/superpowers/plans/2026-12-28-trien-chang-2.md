# Triền chặng 2: kế hoạch thực hiện

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

Trạng thái: **đã duyệt ngày 28/12/2026**. Phần thử trên máy ảo ở Task 13 còn chờ.

**Goal:** Người dùng có thể đăng nhập để sao lưu buổi tập, tạo đoạn đường, và được tự động xếp hạng khi chạy qua đoạn đó.

**Architecture:** App vẫn ghi vào SQLite trước. Khi đã đăng nhập, `SyncEngine` gửi thay đổi lên API NestJS. PostGIS chọn nhanh các cặp buổi tập và đoạn đường nằm gần nhau, rồi một hàm TypeScript thuần kiểm tra chi tiết. Việc so khớp chạy nền qua bảng `match_jobs` trong PostgreSQL.

**Tech Stack:** Node.js 22, NestJS 12, Prisma 7, PostgreSQL 17 + PostGIS 3.7 (`postgis/postgis:17-3.7-alpine`), zod 4, Vitest 5, Docker Compose, Mailpit. App: Flutter 3.47.4, drift 2.36, thêm `http` và `flutter_secure_storage` (cùng phiên bản với QLCT).

**Spec:** `docs/superpowers/specs/2026-12-27-trien-design.md` (mục 3, 5 đến 11) và `docs/superpowers/specs/2026-12-28-trien-spec.md` (user story 55 đến 100).

## Cần chủ dự án quyết định

| # | Câu hỏi | Đề xuất | Lựa chọn khác |
|---|---|---|---|
| 1 | Đặt backend ở đâu? | **Chỉ chạy trên máy bằng Docker trong chặng 2: 0 đồng.** Đưa lên mạng là việc riêng sau Task 13 | Xem bảng chi phí bên dưới |
| 2 | Có cho tạo đoạn từ buổi không bật xếp hạng, hoặc buổi nhập GPX không? | **Có.** Trước khi tạo, app nói rõ hình dạng đoạn sẽ công khai | Chỉ cho tạo từ buổi đã bật xếp hạng. Riêng tư hơn, nhưng thêm một bước |
| 3 | Đăng xuất khi còn buổi chưa tải lên thì sao? | **Giữ tệp trên máy**, đăng nhập lại thì gửi tiếp. Đã gửi hết thì xóa tệp | Như QLCT: cảnh báo rồi xóa. Có thể mất buổi tập |
| 4 | App không có bản đồ nền, vậy tìm đoạn đường thế nào? | **Hiện khoảng cách, hướng đi và dải 3D của đoạn** | Thêm bản đồ nền. Dễ dùng hơn, nhưng ngoài phạm vi đã duyệt |

**Chi phí** (tra ngày 28/12/2026, giá có thể đổi):

| Nơi đặt | Giá | Điều cần biết |
|---|---|---|
| Máy cá nhân, Docker Compose | 0 đồng | Người khác muốn xem phải tự chạy theo README |
| Render miễn phí + Neon miễn phí | 0 đồng | API ngủ sau 15 phút, lần mở đầu chờ khoảng 1 phút. Neon cho 1 GB. Render miễn phí chặn cổng gửi email 25, 465, 587, nên phải tìm cách gửi email khác. Chưa kiểm tra Neon có máy chủ Singapore không |
| Render trả phí | Từ 13 USD/tháng (API 7, database 6), cộng 0,30 USD mỗi GB | Database gói này chỉ có 256 MB RAM, có thể thiếu cho PostGIS. Gói 1 GB RAM là 19 USD |

Nguồn: [Render](https://render.com/pricing), [giới hạn gói miễn phí của Render](https://render.com/docs/free), [Neon](https://neon.com/pricing), [ảnh Docker PostGIS](https://hub.docker.com/r/postgis/postgis).

**Việc chủ dự án cần tự làm:** chạy thử một buổi ngoài trời ít nhất 30 phút trên điện thoại thật, tốt nhất là trước Task 8, rồi gửi tệp GPX xuất ra. Mọi ngưỡng so khớp đang dựa trên GPS mô phỏng. Chưa thử thì vẫn làm tiếp được, nhưng ngưỡng có thể phải chỉnh lại.

## Điểm khác với thiết kế đã duyệt

Duyệt kế hoạch này là duyệt luôn các điểm sau.

1. **Đo chiều dài trên đường đã làm mượt.** Thiết kế loại lần chạy lệch quá 15% chiều dài. Bản thử cho thấy: GPS nhiễu 10 m làm đường thô dài thêm khoảng 47%, nên người chạy đúng cũng bị loại. Đo trên đường đã làm mượt thì 296 trên 300 lần chạy đúng tuyến được nhận.
2. **Dùng kiểu `geography` thay cho `geometry`.** Khoảng cách tính thẳng bằng mét, vẫn dùng chỉ mục GiST.
3. **Điểm GPS sai thứ tự thời gian bị bỏ qua, không làm hỏng cả lần tải lên.** GPS thật có lúc trả điểm cũ. Từ chối cả buổi sẽ làm người dùng mất bản sao lưu.
4. **Che thêm quanh điểm GPS thô đầu và cuối.** Điểm đầu có thể sai xa vài km. Chỉ che quanh điểm đó thì lộ nhà thật.
5. **Bộ xử lý nền giữ việc theo thời hạn 5 phút** thay vì giữ khóa suốt lúc tính. Máy chủ chết giữa chừng thì việc tự được làm lại và vẫn bị đếm là một lần thử.
6. **Thời gian xếp hạng làm tròn đến giây**, vì GPS chỉ chính xác cỡ đó. Nhờ vậy quy tắc "bằng nhau thì ai đạt trước đứng trên" mới có tác dụng.

## Global Constraints

- Mã backend ở `trien/backend`. Mỗi task một nhánh và một pull request; Claude merge khi CI xanh. Không merge khi CI đỏ.
- Chưa đăng nhập thì app dùng đủ như chặng 1 và **không gọi mạng lần nào**.
- `ranked` mặc định tắt. Buổi nhập từ GPX không bao giờ được xếp hạng; database cũng chặn.
- Bỏ mọi điểm trong 200 m quanh điểm đầu và điểm cuối trước khi so khớp hoặc tạo đoạn. Không so khớp xuyên qua chỗ bị cắt.
- Đoạn dài 300 m đến 20 km. Mỗi buổi tối đa 50.000 điểm và 10 MB sau giải nén.
- Mọi đường dẫn mới cần đăng nhập. Buổi tập của người khác trả 404, giống hệt buổi không tồn tại.
- Người khác chỉ thấy: tên hiển thị, thành tích, ngày. Không trả về id người dùng, email, giờ trong ngày hay đường chạy.
- Nhật ký máy chủ không chứa tọa độ, email hay nội dung gửi lên.
- Lỗi API có dạng `{code, message, fields?, current?}` như QLCT. App dịch `code`.
- Chữ giao diện là tiếng Việt, số thập phân dùng dấu phẩy. Màu và cỡ chữ lấy từ `theme.dart`. Vùng chạm tối thiểu 48×48, chữ to 1,3 lần không tràn.
- `DESIGN.md` không được đưa lên repo.
- Cổng trên máy: PostgreSQL 5433, Mailpit 1026 và 8026, API 3001. QLCT đang dùng 5432, 1025, 8025, 3000.
- Chép từ QLCT thì ghi nguồn trong README. Không sửa gì trong `flutter_qlct`.

## Review Focus

1. **Phiên đăng nhập hết hạn khi đang ghi:** buổi tập phải ghi tiếp vào đúng database, không chuyển sang database của khách. (Task 6)
2. **Máy chủ từ chối một buổi tập** (ví dụ quá 50.000 điểm): buổi vẫn còn trên máy và app nói rõ. Mã QLCT xóa bản ghi bị từ chối, nên không được chép nguyên. (Task 7)
3. **Điểm GPS không rõ sai số** được lưu là `infinity`, và `jsonEncode` báo lỗi với giá trị này: phải gửi `null`. (Task 7)
4. **Điểm GPS đầu tiên sai 5 km:** vùng riêng tư vẫn che nơi xuất phát thật. (Task 3)
5. **Tắt xếp hạng khi không có mạng:** app nói thành tích vẫn còn trên bảng cho tới khi gửi được. (Task 11)

## Không làm trong chặng 2

Báo cáo lỗi Sentry, trang web xóa tài khoản, sao lưu database tự động, triển khai lên Render (QLCT đã có, chép sang khi đưa app lên mạng). Gộp đoạn trùng nhau, báo xấu tên đoạn, thông báo đẩy, bản đồ nền.

## Cấu trúc tệp

```text
shared/track_cases.json            dữ liệu chung để Dart và TypeScript ra cùng kết quả
backend/
  docker-compose.yml  Dockerfile  .env.example
  prisma/schema.prisma  prisma/migrations/
  src/auth, common, config, database, health, mail, maintenance, users   chép từ QLCT rồi sửa
  src/track/track.ts               lọc điểm, che vùng riêng tư
  src/track/track-data.ts          kiểm tra, nén và giải nén đường đi
  src/activities/                  buổi tập
  src/sync/                        số revision và GET /sync
  src/segments/match.ts            so khớp, hàm thuần
  src/segments/build-segment.ts    cắt một đoạn từ buổi tập, hàm thuần
  src/segments/segments.*.ts       API đoạn đường và bảng xếp hạng
  src/segments/match-worker.ts     xử lý match_jobs
  scripts/seed-demo.ts             200 người, 5.000 buổi
  test/                            test API với PostGIS thật
app/lib/
  account/api_client.dart          gọi API, đổi token
  account/account_controller.dart  đăng nhập, đổi database theo tài khoản
  account/workspace.dart           database, store, recording, sync của một tài khoản
  data/sync_engine.dart            gửi và nhận thay đổi
  track/privacy.dart               khoảng được phép tạo đoạn
  screens/settings_screen.dart     đổi từ data_screen.dart
  screens/account/                 đăng nhập, đăng ký, nhập mã, đặt lại mật khẩu
  screens/segments_screen.dart     tab Đoạn đường
  screens/segment_screen.dart      một đoạn và bảng xếp hạng
  screens/new_segment_screen.dart  chọn khoảng, đặt tên
```

## Bảng dữ liệu máy chủ

Ngoài `users`, `sessions`, `email_codes` của QLCT (`full_name` đổi thành `display_name`, giữ `last_revision`):

```sql
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE TYPE sport AS ENUM ('run', 'ride', 'hike');

CREATE TABLE activities (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE,
  sport sport NOT NULL,
  name text NOT NULL,
  started_at timestamptz(3) NOT NULL,
  ended_at timestamptz(3) NOT NULL,
  distance_m float8 NOT NULL,          -- máy chủ tự tính
  ascent_m float8 NOT NULL,            -- app gửi, chỉ chủ buổi tập thấy
  moving_ms integer NOT NULL,          -- máy chủ tính từ các chặng
  imported boolean NOT NULL,
  ranked boolean NOT NULL DEFAULT false,
  revision bigint NOT NULL,
  created_at timestamptz(3) NOT NULL DEFAULT now(),
  updated_at timestamptz(3) NOT NULL,
  deleted_at timestamptz(3),
  CHECK (NOT (imported AND ranked))
);
CREATE INDEX ON activities (user_id, revision);

CREATE TABLE activity_tracks (
  activity_id uuid PRIMARY KEY REFERENCES activities ON DELETE CASCADE,
  data bytea NOT NULL,                              -- JSON gốc đã nén gzip
  open_path geography(MultiLineString, 4326)        -- đã cắt vùng riêng tư; null nếu không còn gì
);
CREATE INDEX ON activity_tracks USING gist (open_path);

CREATE TABLE segments (
  id uuid PRIMARY KEY,
  created_by uuid REFERENCES users ON DELETE SET NULL,   -- xóa tài khoản thì đoạn còn, tên mất
  sport sport NOT NULL,
  name text NOT NULL,
  length_m float8 NOT NULL CHECK (length_m BETWEEN 300 AND 20000),
  points jsonb NOT NULL,                                 -- [[lat, lng, độ cao | null], ...]
  start_point geography(Point, 4326) NOT NULL,
  end_point geography(Point, 4326) NOT NULL,
  created_at timestamptz(3) NOT NULL DEFAULT now()
);
CREATE INDEX ON segments USING gist (start_point);
CREATE INDEX ON segments (created_by);

CREATE TABLE segment_efforts (
  id bigserial PRIMARY KEY,
  segment_id uuid NOT NULL REFERENCES segments ON DELETE CASCADE,
  activity_id uuid NOT NULL REFERENCES activities ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE,
  started_at timestamptz(3) NOT NULL,
  finished_at timestamptz(3) NOT NULL,
  elapsed_s integer NOT NULL CHECK (elapsed_s > 0),
  UNIQUE (segment_id, activity_id, started_at)
);
CREATE INDEX ON segment_efforts (segment_id, user_id, elapsed_s, finished_at);
CREATE INDEX ON segment_efforts (activity_id);
CREATE INDEX ON segment_efforts (user_id);

CREATE TABLE match_jobs (
  id bigserial PRIMARY KEY,
  activity_id uuid REFERENCES activities ON DELETE CASCADE,
  segment_id uuid REFERENCES segments ON DELETE CASCADE,
  attempts integer NOT NULL DEFAULT 0,
  run_after timestamptz(3) NOT NULL DEFAULT now(),
  last_error text,                                       -- chỉ tên loại lỗi
  CHECK (num_nonnulls(activity_id, segment_id) = 1)
);
CREATE INDEX ON match_jobs (run_after);
CREATE INDEX ON match_jobs (activity_id);
CREATE INDEX ON match_jobs (segment_id);
```

Trong `schema.prisma`, cột `geography` khai báo `Unsupported("geography(...)")`; đọc và ghi bằng `$queryRaw` và `$executeRaw` có tham số. Migration viết SQL bằng tay và áp dụng bằng `prisma migrate deploy`. Không dùng `migrate dev`, vì nó có thể coi bảng `spatial_ref_sys` của PostGIS là sai lệch.

## API

| Đường dẫn | Gửi lên | Trả về |
|---|---|---|
| `/v1/auth/*`, `GET/PATCH/DELETE /v1/me` | Như QLCT, `fullName` đổi thành `displayName` | Như QLCT |
| `PUT /v1/activities/{id}` | `{sport, name, ascentM, imported, ranked, legs, points}`, nén gzip | 200, `ActivityRecord`. Đã có thì trả bản hiện tại, không ghi đè |
| `PATCH /v1/activities/{id}` | `{name?}` hoặc `{ranked?}`, ít nhất một | 200, `ActivityRecord` |
| `DELETE /v1/activities/{id}` | | 204, gọi lại vẫn 204 |
| `GET /v1/activities/{id}/track` | | `{legs, points}` |
| `GET /v1/activities/{id}/efforts` | | `{status, efforts: [{segmentId, segmentName, elapsedS, startedAt}]}` |
| `GET /v1/sync?since=&limit=` | | `{activities, revision, hasMore}` |
| `POST /v1/segments` | `{id, activityId, name, fromM, toM}` | 201, `SegmentDetail`. Gửi lại cùng `id` thì trả đoạn đã tạo |
| `GET /v1/segments?near=21.03,105.85` | | `{segments: [{id, name, sport, lengthM, startLat, startLng}]}`, tối đa 50, trong 10 km, gần nhất trước |
| `GET /v1/segments/{id}` | | `SegmentDetail` |
| `DELETE /v1/segments/{id}` | | 204, hoặc 409 `segment_in_use` |

```ts
type Legs = [startMs: number, endMs: number][];
type Points = [leg: number, lat: number, lng: number, altitude: number | null, accuracy: number | null, timeMs: number][];

interface ActivityRecord {
  id: string; sport: Sport; name: string; startedAt: string; endedAt: string;
  distanceM: number; ascentM: number; movingMs: number;
  imported: boolean; ranked: boolean; revision: number; deletedAt: string | null;
}
interface SegmentDetail {
  id: string; name: string; sport: Sport; lengthM: number;
  points: [number, number, number | null][];
  creatorName: string | null; canDelete: boolean; matching: boolean;
  leaderboard: { place: number; name: string; isMe: boolean; elapsedS: number; date: string }[]; // 50 người đầu
  me: { place: number; elapsedS: number; date: string } | null;
  myEfforts: { activityId: string; elapsedS: number; date: string }[]; // 20 lần gần nhất của người xem
}
```

`status` của thành tích: `off` (chưa bật xếp hạng), `pending`, `done`, `failed`. `date` dạng `YYYY-MM-DD` theo giờ Việt Nam.

Mã lỗi mới: `not_found`, `record_deleted`, `imported_not_rankable`, `segment_out_of_range` (qua chỗ tạm dừng hoặc vùng riêng tư), `segment_length_invalid`, `segment_in_use`.

## Cách so khớp

Đã chạy thử bằng script tạm trên đường tổng hợp dài 1 km. Kết quả là căn cứ cho các con số dưới đây:

| Trường hợp | Kết quả bản thử |
|---|---|
| Đúng tuyến, sạch | Khớp, đúng 333 giây |
| Nhiễu 5 m (nhiễu trôi như GPS thật) | 300/300 khớp, thường lệch 2 giây |
| Nhiễu 10 m | 296/300 khớp, thường lệch 4 giây, 5% số lần lệch từ 9 giây |
| Nhiễu 10 m nhảy ngẫu nhiên từng giây, không trôi | **0/300 khớp.** GPS thật thường trôi chậm nên ít gặp, nhưng chỉ thử ngoài trời mới biết chắc |
| Ngược chiều, bỏ dở, vòng thêm 400 m, mất tín hiệu 45 giây | Không khớp |
| Vòng khép kín, chạy 3 vòng | 3 thành tích, không trùng |
| Tạm dừng 120 giây giữa đoạn | Khớp, cộng đủ 120 giây |

**Bước 1, PostGIS chọn ứng viên:** cùng môn, và `open_path` cách cả điểm đầu lẫn điểm cuối của đoạn không quá 30 m (`ST_DWithin`). Lấy 30 thay vì 25 để không bỏ sót vì sai số làm tròn.

**Bước 2, `matchSegment` kiểm tra**, trên tọa độ mét phẳng quanh điểm đầu đoạn:

1. **Lần đi qua:** mỗi đoạn đường liền mạch nằm trong vòng 25 m quanh một đầu là một lần. Thời điểm qua là chỗ gần đầu đoạn nhất, nội suy giữa hai điểm GPS.
2. **Ghép đầu với cuối:** xét từng lần qua điểm cuối theo thứ tự. Với mỗi lần, thử các lần qua điểm đầu từ gần nhất lùi dần, không lùi quá cuối thành tích trước. Lấy cặp đầu tiên đạt mọi điều kiện. Nhờ vậy GPS rung ở vạch đầu không tạo hai thành tích.
3. **Chiều dài:** lệch không quá 15%. Cả hai bên đo trên đường đã làm mượt: mỗi điểm là trung bình các điểm cùng phần, trong ±5 giây và cách không quá 25 m. Giới hạn 25 m giữ cho cua gắt không bị cắt ngắn.
4. **Đúng đường, đúng thứ tự:** lấy mẫu đoạn mỗi 20 m, đường chạy mỗi 10 m. Đếm số mẫu dài nhất khớp trong 25 m và đúng thứ tự (quy hoạch động như dãy con chung dài nhất). Cần ít nhất 95%.
5. **Loại** nếu hai điểm liền nhau cùng chặng cách nhau trên 30 giây, hoặc tốc độ trung bình vượt 7 m/s (chạy), 20 m/s (đạp xe), 4 m/s (leo núi).

```ts
// Số mẫu của đoạn khớp đúng thứ tự. 20 km mất khoảng 40 ms.
let row = new Uint16Array(run.length + 1);
for (const sample of samples) {
  const next = new Uint16Array(run.length + 1);
  for (let i = 1; i <= run.length; i++) {
    next[i] = Math.max(next[i - 1], row[i] + (distance(sample, run[i - 1]) <= 25 ? 1 : 0));
  }
  row = next;
}
return row[run.length] / samples.length;
```

**Giới hạn phải ghi vào README:** đường vòng dưới 15% vẫn được tính. Đứng chờ ngay vạch đầu có thể bị cộng cả giờ chờ. Người rành kỹ thuật có thể gửi dữ liệu giả.

## Cách test với PostgreSQL thật

- Giống QLCT: `docker compose up -d --wait`, rồi `npm run test:e2e`. Test tự chạy migration trên database `trien_test` và chỉ nhận database có tên kết thúc bằng `_test`.
- Test gọi API đầy đủ qua `TestApp`, chỉ thay phần gửi email. Không giả lập database.
- Bộ xử lý nền không tự chạy khi test. Test gọi `await app.runJobs()` để kết quả luôn giống nhau.
- CI dùng cùng ảnh `postgis/postgis:17-3.7-alpine` làm service. Ảnh này chỉ có bản amd64, đủ cho máy hiện tại và GitHub Actions.

## Thứ tự

```text
1 Khung backend → 2 Tài khoản → 3 Lọc điểm chung → 4 API buổi tập → 5 Database app → 6 Đăng nhập → 7 Đồng bộ
      → 8 So khớp → 9 Đoạn đường → 10 Xếp hạng → 11 Chi tiết → 12 Tab Đoạn đường → 13 Hoàn thiện
```

Xong Task 7 là có bản demo sao lưu và đồng bộ. Xong Task 13 là xong chặng 2.

---

### Task 1: Khung backend, PostGIS và CI

**Files:**
- Create: `backend/` gồm `package.json`, `tsconfig*.json`, `nest-cli.json`, `vitest.config.mts`, `.prettierrc`, `.oxlintrc.json`, `.gitattributes`, `.gitignore`, `.dockerignore`, `Dockerfile`, `docker-compose.yml`, `docker/create-test-db.sql`, `.env.example`, `prisma.config.ts`, `prisma/schema.prisma`, `prisma/migrations/20261228000000_init/migration.sql`, `src/main.ts`, `src/app.module.ts`, `src/app.setup.ts`, `src/common/`, `src/config/`, `src/database/`, `src/health/`
- Modify: `.github/workflows/ci.yml`
- Test: `backend/src/config/env.spec.ts`, `backend/test/app.e2e-spec.ts`, `backend/test/test-app.ts`, `global-setup.ts`, `setup-env.ts`

**Interfaces:**
- Produces: `setupApp(app)`, `ApiError(status, body)`, `validationPipe`, `BackgroundTasks.run(name, task)` và `drain()`, `PrismaService`, `ENV`, `TestApp.start()`, `TestApp.stop()`

- [ ] **Step 1: Chép khung từ QLCT.** Bỏ `@sentry/node`, `error-reporting`, `pages`, `public`, `CONTACT_EMAIL`, `SENTRY_DSN`. Đổi tên `qlct` thành `trien`, đổi cổng theo Global Constraints. `.gitignore` của repo chặn `.env.*` nhưng đã chừa `.env.example`.
- [ ] **Step 2: Viết test**

```ts
it('GET /v1/health trả ok khi có database', ...);
it('PostGIS hoạt động', async () => {
  const [row] = await app.prisma.$queryRaw<{ metres: number }[]>`
    SELECT ST_Distance('POINT(105.8 21)'::geography, 'POINT(105.8 21.001)'::geography) AS metres`;
  expect(row.metres).toBeCloseTo(110.7, 0);
});
it('đường dẫn lạ trả {code: "not_found"}, không lộ chi tiết lỗi', ...);
```

- [ ] **Step 3: Chạy** `npm run test:e2e` → FAIL vì chưa có extension.
- [ ] **Step 4: Viết migration đầu** gồm `CREATE EXTENSION postgis` và ba bảng `users`, `sessions`, `email_codes`. Chạy lại → PASS.
- [ ] **Step 5: Compose đầy đủ.** Thêm dịch vụ `migrate` (chạy một lần) và `api` trong profile `full`. `docker compose --profile full up -d --wait` rồi `curl http://localhost:3001/v1/health` → `{"status":"ok"}`.
- [ ] **Step 6: CI.** Thêm job `backend`: `npm ci`, `build`, `typecheck`, `lint`, `format:check`, `test`, `test:e2e`, `docker build`. Giữ nguyên job `app`.
- [ ] **Step 7: Commit** `feat(backend): khung API và PostGIS`

---

### Task 2: Tài khoản

**Files:**
- Create: `backend/src/auth/`, `backend/src/mail/`, `backend/src/users/`, `backend/src/maintenance/`
- Test: `backend/test/auth.e2e-spec.ts`, `session.e2e-spec.ts`, `account.e2e-spec.ts`, `limits.e2e-spec.ts`, `backend/src/mail/mail.service.spec.ts`

**Interfaces:**
- Produces: `AccessGuard`, `@CurrentUser() user: User`, `SessionTokens {accessToken, expiresIn, refreshToken, user: Profile}`, `Profile {id, email, displayName}`, `UsersService.remove(id)`, `TestApp.signUp(email?, password?, displayName?)`

- [ ] **Step 1: Chép test của QLCT**, đổi `fullName` thành `displayName` (1 đến 40 ký tự), bỏ phần danh mục mặc định và trang web. Thêm:

```ts
it('xóa tài khoản cần đúng mật khẩu', ...);                        // sai → 403 wrong_password
it('đăng ký email đã có không cho biết email đó tồn tại', ...);    // vẫn 204
```

- [ ] **Step 2: Chạy** → FAIL. **Step 3: Chép và sửa mã.** Bỏ `DEFAULT_CATEGORIES`, `AccountDeletionController`, mục đích email `delete`. Email ký tên Triền.
- [ ] **Step 4: Chạy** `npm run test:e2e` → PASS. Thử tay: đăng ký, xem mã ở `http://localhost:8026`.
- [ ] **Step 5: Commit** `feat(backend): tài khoản, xác minh email, phiên đăng nhập`

---

### Task 3: Lọc điểm và vùng riêng tư, giống nhau ở app và máy chủ

Máy chủ phải tự tính quãng đường, nên bộ lọc của chặng 1 cần bản TypeScript. Hai bản phải ra cùng số, nếu không quãng đường sẽ nhảy sau khi đồng bộ.

**Files:**
- Create: `app/lib/track/privacy.dart`, `app/tool/track_cases.dart`, `shared/track_cases.json`, `backend/src/track/track.ts`
- Test: `app/test/track/privacy_test.dart`, `app/test/track/track_cases_test.dart`, `backend/src/track/track.spec.ts`

**Interfaces:**
- Consumes: `TrackAccumulator`, `TrackPoint`, `Sport` của app
- Produces:

```dart
const privacyRadiusM = 200.0;
typedef OpenRange = ({double fromM, double toM});
/// Khoảng được dùng để tạo đoạn, theo quãng đường của [TrackSummary.kept].
List<OpenRange> openRanges(List<TrackPoint> points, TrackSummary summary);
```

```ts
export type Sport = 'run' | 'ride' | 'hike';
export interface TrackPoint { leg: number; lat: number; lng: number; altitude: number | null; accuracy: number | null; timeMs: number }
export interface AcceptedPoint extends TrackPoint { distanceM: number; part: number; kept: boolean }
export function acceptPoints(points: TrackPoint[], sport: Sport): AcceptedPoint[];
export function trackDistance(accepted: AcceptedPoint[]): number;
/** Mỗi phần tử là đường đi không bị vùng riêng tư cắt; bên trong có thể có tạm dừng (part đổi). */
export function openStretches(points: TrackPoint[], accepted: AcceptedPoint[]): AcceptedPoint[][];
export function openRanges(stretches: AcceptedPoint[][]): [fromM: number, toM: number][];
```

- [ ] **Step 1: Viết test vùng riêng tư (Dart)**

```dart
test('bỏ 200 m đầu và cuối', () {              // đường thẳng 1000 m, mỗi 10 m một điểm
  final range = openRanges(points, summary).single;
  expect(range.fromM, closeTo(210, 10));
  expect(range.toM, closeTo(790, 10));
});
test('điểm đầu sai 5 km vẫn che nơi xuất phát thật', ...);  // không khoảng nào chạm 200 m quanh điểm đúng đầu tiên
test('chạy ngang qua nhà giữa buổi thì tách làm hai khoảng', ...);
test('tạm dừng tách làm hai khoảng', ...);
test('buổi ngắn hơn 400 m không còn khoảng nào', ...);      // rỗng
test('không có điểm nào', ...);                             // rỗng, không lỗi
```

- [ ] **Step 2: Chạy** → FAIL. **Step 3: Viết `openRanges`.** Tâm che gồm bốn điểm: điểm thô đầu, điểm thô cuối, điểm đầu và điểm cuối của `summary.kept` (đã bỏ điểm lẻ loi). Khoảng cần ít nhất hai điểm liền nhau cùng `part`.
- [ ] **Step 4: Sinh dữ liệu chung.** `dart run tool/track_cases.dart` ghi `shared/track_cases.json`, mỗi ca có `name, sport, points, distanceM, open`. Các ca: đường thẳng, nhiễu, sai số trên 25 m, sai số không rõ (`null`), điểm nhảy, neo lại, thời gian lùi, hai chặng, điểm đầu sai 5 km, vòng qua nhà, không có điểm. `track_cases_test.dart` tính lại và so với tệp, để tệp không bị cũ.
- [ ] **Step 5: Viết test TypeScript** đọc tệp đó, so `distanceM` lệch dưới 0,01 m và `open` lệch dưới 0,01 m. Chạy → FAIL.
- [ ] **Step 6: Viết `track.ts`** theo đúng thứ tự bước của `track_accumulator.dart`. Khác một điểm: trả về cả điểm được nhận khi đứng yên (`kept: false`), vì bước tìm chỗ mất tín hiệu cần biết GPS vẫn còn. Sai số `null` là không đáng tin, bỏ điểm.
- [ ] **Step 7: Chạy cả hai bên** → PASS. **Commit** `feat: lọc điểm và vùng riêng tư dùng chung cho app và máy chủ`

---

### Task 4: API buổi tập và đồng bộ

**Files:**
- Create: `backend/prisma/migrations/20261229000000_activities/migration.sql`, `backend/src/track/track-data.ts`, `backend/src/activities/`, `backend/src/sync/`
- Modify: `backend/prisma/schema.prisma`, `backend/src/app.module.ts`, `backend/src/app.setup.ts`
- Test: `backend/src/track/track-data.spec.ts`, `backend/test/activities.e2e-spec.ts`, `sync.e2e-spec.ts`, `privacy.e2e-spec.ts`, `backend/test/tracks.ts`

**Interfaces:**
- Consumes: `AccessGuard`, `acceptPoints`, `trackDistance`, `openStretches`
- Produces:

```ts
export const trackSchema: z.ZodType<{ legs: Legs; points: Points }>;
export function packTrack(track): Buffer;  export function unpackTrack(data: Buffer): { legs: Legs; points: TrackPoint[] };
class ChangesService { run<T>(userId, change: (tx, revision: bigint) => Promise<T>): Promise<T> }   // chép từ QLCT
class ActivitiesService { save(userId, id, input); edit(userId, id, changes); remove(userId, id); track(userId, id): Promise<Buffer> }
// test/tracks.ts
export function line(options: { fromM?: number; toM: number; speed?: number; startMs?: number; leg?: number; noiseM?: number }): Points;
```

- [ ] **Step 1: Viết test**

```ts
it('lưu buổi tập và tự tính quãng đường', ...);          // app gửi thêm distanceM: 999999 → bị bỏ qua, trả ≈ 1000
it('gửi lại cùng buổi trả bản hiện tại, không tạo bản thứ hai', ...); // revision không đổi, tên đã sửa vẫn giữ
it('gửi đè lên id của người khác trả 404', ...);
it('sửa tên không làm đổi ranked, và ngược lại', ...);
it('buổi GPX không bật xếp hạng được', ...);             // PUT → 400 validation_failed; PATCH → 409 imported_not_rankable
it('xóa thì mất đường đi, còn dấu xóa cho máy khác', ...); // không còn dòng activity_tracks; /sync có deletedAt; tên trống
it('PUT sau khi xóa trả 409 record_deleted', ...);
it('đủ 50.000 điểm thì nhận, 50.001 thì từ chối', ...);
it('gzip bung ra hơn 10 MB trả 413', ...);               // tệp nén nhỏ hơn 100 KB
it('điểm lùi thời gian và sai số null vẫn được nhận', ...);
it('từ chối lat 91, lng 181, chặng chồng nhau, điểm thuộc chặng không có', ...); // từng ca 400
it('GET track trả lại đúng dữ liệu đã gửi', ...);
it('/sync chia trang không sót buổi nào', ...);          // limit=2 với 5 buổi
it('người lạ nhận 404 y như id không tồn tại', ...);     // GET track, PATCH, DELETE: so toàn bộ nội dung trả về
it('mọi đường dẫn đều cần đăng nhập', ...);              // 401 unauthorized
it('nhật ký máy chủ không có tọa độ khi database lỗi', ...);
```

- [ ] **Step 2: Chạy** → FAIL. **Step 3: Viết migration** cho `activities`, `activity_tracks`.
- [ ] **Step 4: Viết mã.** Đăng ký `json({limit: '10mb'})` cho `/v1/activities` **trước** bộ đọc 100 KB chung; giới hạn này tính sau giải nén. Tính quãng đường và `open_path` trước khi mở giao dịch, để không giữ khóa lâu. `GET track` gửi thẳng dữ liệu đã nén với `Content-Encoding: gzip`. `startedAt`, `endedAt` lấy từ chặng đầu và chặng cuối.
- [ ] **Step 5: Chạy** → PASS. **Commit** `feat(backend): lưu và đồng bộ buổi tập`

---

### Task 5: Nâng cấp database trên máy

**Files:**
- Modify: `app/lib/data/database.dart`, `app/lib/data/activity_store.dart`, `app/pubspec.yaml`
- Create: `app/drift_schemas/`, `app/test/data/generated/`
- Test: `app/test/data/migration_test.dart`, `app/test/data/activity_store_test.dart`

**Interfaces:**
- Produces:

```dart
enum ChangeKind { create, rename, rank, delete }
class Outbox extends Table { seq, activityId, kind }            // không lưu nội dung: đọc buổi tập lúc gửi
class SyncCursor extends Table { id, revision }
// Activities thêm: ranked (false), trackSaved (true), uploadError (null)

class Activity { ...; final bool ranked, trackSaved; final String? uploadError; }
class ActivityStore {
  ActivityStore(AppDatabase db, {bool synced = false});          // synced: ghi thêm vào Outbox
  Future<void> setRanked(String id, bool ranked);                // StateError nếu buổi nhập từ GPX
  Stream<Set<ChangeKind>> watchPending(String id);
  Future<int> unsentCount();                                     // số buổi còn thay đổi chưa gửi
}
```

- [ ] **Step 1: Lưu cấu trúc bản 1 trước khi sửa.** `dart run drift_dev schema dump lib/data/database.dart drift_schemas/`, rồi `drift_dev schema generate --data-classes --companions drift_schemas test/data/generated`.
- [ ] **Step 2: Viết test**

```dart
test('nâng từ bản 1 giữ nguyên buổi, chặng và điểm', ...);  // ranked false, trackSaved true, quãng đường không đổi
test('nâng cấp khi đang có buổi dang dở vẫn khôi phục được', ...);
test('cấu trúc sau nâng cấp giống database mới tạo', ...);  // SchemaVerifier
test('khách: không ghi gì vào Outbox', ...);
test('có tài khoản: kết thúc và nhập GPX ghi create; đổi tên, bật xếp hạng, xóa ghi đúng loại', ...);
test('buổi đang ghi chưa vào Outbox', ...);
test('thay đổi và dòng Outbox cùng thành công hoặc cùng thất bại', ...);
test('không bật xếp hạng cho buổi GPX', ...);
```

- [ ] **Step 3: Chạy** → FAIL. **Step 4: Tăng `schemaVersion` lên 2**, viết `onUpgrade`: ba `addColumn`, hai `createTable`. Giữ `beforeOpen` bật khóa ngoại. Sinh lại mã.
- [ ] **Step 5: Chạy toàn bộ** `flutter test` → PASS, 149 test cũ vẫn qua. **Commit** `feat(app): nâng cấp database cho đồng bộ và xếp hạng`

---

### Task 6: Đăng nhập trong app và màn Cài đặt

**Files:**
- Create: `app/lib/account/api_client.dart`, `account_controller.dart`, `workspace.dart`, `account_errors.dart`, `app/lib/screens/account/login_screen.dart`, `register_screen.dart`, `verify_email_screen.dart`, `reset_password_screen.dart`
- Rename: `app/lib/screens/data_screen.dart` → `settings_screen.dart` (`DataScreen` → `SettingsScreen`), cùng tệp test
- Modify: `app/lib/main.dart`, `app/lib/app/app_scope.dart`, `app/lib/app/shell.dart`, `app/lib/screens/today_screen.dart`, `app/lib/screens/record_screen.dart`, `app/lib/data/database.dart`, `app/android/app/src/main/AndroidManifest.xml`, `app/pubspec.yaml`, `app/test/support/harness.dart`, `app/integration_test/recording_test.dart`
- Test: `app/test/account/api_client_test.dart`, `account_controller_test.dart`, `app/test/screens/account_screens_test.dart`, `settings_screen_test.dart`, `app/test/support/fake_api.dart`

**Interfaces:**
- Consumes: `ActivityStore`, `RecordingController`, API ở Task 2
- Produces:

```dart
String? configuredApiUrl();   // null ở bản release không có --dart-define=API_URL=https://...
class ApiClient { Future<Map<String, dynamic>?> send(String method, String path, {Map<String, dynamic>? body, bool gzip = false}); }
class AccountUser { final String id, email, displayName; }
enum AccountState { unavailable, guest, signedIn, needsLogin }

class Workspace {
  static Future<Workspace> open({AccountUser? user, ...});
  final AppDatabase database; final ActivityStore store; final RecordingController recording;
  Future<void> close();
}
class AccountController extends ChangeNotifier {
  AccountState get state; AccountUser? get user; Workspace get workspace;
  Future<void> restore();
  Future<void> register({required String email, required String password, required String displayName});
  Future<void> verifyEmail(...); Future<void> signIn(...); Future<void> signOut();
  Future<void> rename(String displayName); Future<void> deleteAccount(String password);
}
static Future<AppDatabase> AppDatabase.open({String? userId});   // khách giữ nguyên trien.db; tài khoản dùng trien_<id>.db
```

`AppScope` thêm `account`.

- [ ] **Step 1: Viết test điều khiển tài khoản**

```dart
test('khách không gọi mạng lần nào', ...);                 // mở app, ghi, kết thúc: log của FakeApi rỗng
test('đăng nhập chuyển sang database riêng, đăng xuất về lại buổi của khách', ...);
test('đang ghi thì không cho đăng nhập, đăng xuất, xóa tài khoản', ...);
test('phiên hết hạn khi đang ghi: giữ database, buổi ghi tiếp', () async {
  await controller.workspace.recording.start(Sport.run);
  api.endSession();
  await expectLater(client.send('GET', '/me'), throwsA(isA<SessionExpired>()));
  expect(controller.state, AccountState.needsLogin);
  expect(controller.workspace.recording.phase, RecordingPhase.recording);
});
test('mở lại app khi mất khóa Keystore: vẫn thấy buổi của tài khoản, trạng thái needsLogin', ...);
test('needsLogin mà đăng nhập tài khoản khác thì bị từ chối', ...); // phải đăng xuất trước
test('đăng xuất: hết việc chờ gửi thì xóa tệp, còn thì giữ tệp', ...);
test('xóa tài khoản xóa tệp trên máy', ...);
test('nhiều yêu cầu cùng hết token chỉ đổi token một lần', ...);
```

- [ ] **Step 2: Chạy** → FAIL. **Step 3: Viết mã.** Chép `ApiClient` của QLCT, thêm nén gzip. Khác `AuthService` của QLCT: phiên hết hạn không đóng database. Id, email và tên của tài khoản lưu trong `SharedPreferences`; token nằm trong `flutter_secure_storage`. `main.dart` bọc `AppScope` bằng key theo id tài khoản, nên đổi tài khoản là dựng lại cả app với đúng database. Manifest chính thêm quyền `INTERNET`, hiện chỉ có ở bản debug.
- [ ] **Step 4: Viết test màn hình**

```dart
appTest('Hôm nay có nút Cài đặt mở nhập GPX, sáng tối, tài khoản', ...);
appTest('đăng ký, nhập mã, vào app', ...);
appTest('sai mật khẩu, mất mạng, mã sai, quá nhiều lần: mỗi lỗi một câu', ...);
appTest('đăng nhập khi chưa xác minh thì mở màn nhập mã', ...);
appTest('bản không có máy chủ không hiện phần tài khoản', ...);
appTest('hộp xóa tài khoản nói đoạn đường còn lại', ...);
appTest('các màn tài khoản không tràn ở màn nhỏ, chữ to', ...);  // 360×640, 1,3 lần
```

- [ ] **Step 5: Viết màn hình** theo kiểu `Panel`, `PrimaryButton` có sẵn; logic lấy từ các màn của QLCT. Tab thứ tư giữ `DỮ LIỆU` tới Task 12. Các câu cố định:
  - Đăng ký, dưới ô tên: `Tên này hiện trên bảng xếp hạng. Không cần dùng tên thật.`
  - Xóa tài khoản: `Mọi buổi tập và thành tích của bạn sẽ bị xóa hẳn. Đoạn đường bạn đã tạo vẫn còn, nhưng không còn tên bạn.`
  - Đăng xuất khi còn việc: `Còn {n} buổi chưa tải lên. Chúng được giữ trên máy này và sẽ gửi khi bạn đăng nhập lại.`
  - Sửa hai câu đang nói dữ liệu chỉ nằm trên máy (`data_screen.dart` và `record_screen.dart:398`): chỉ hiện câu cũ khi là khách.
- [ ] **Step 6: Chạy** → PASS; `flutter build apk --release` → thành công, mở được, không có phần tài khoản. **Commit** `feat(app): tài khoản và màn cài đặt`

---

### Task 7: Đồng bộ trong app

**Files:**
- Create: `app/lib/data/sync_engine.dart`, `app/lib/data/track_json.dart`
- Modify: `app/lib/data/activity_store.dart`, `app/lib/account/workspace.dart`, `account_controller.dart`, `app/lib/screens/detail_screen.dart`, `today_screen.dart`, `settings_screen.dart`, `app/lib/widgets/activity_row.dart`
- Test: `app/test/data/sync_test.dart`, `app/test/data/track_json_test.dart`, bổ sung test các màn trên

**Interfaces:**
- Consumes: `Outbox`, `ApiClient`, API ở Task 4
- Produces:

```dart
enum SyncState { synced, syncing, waiting, failed }
class SyncEngine { SyncEngine(AppDatabase db, ApiClient api); ValueListenable<SyncState> get state; Future<void> sync(); void stop(); }
Map<String, dynamic> trackToJson(List<LegRow> legs, List<TrackPoint> points);
class ActivityStore {
  /// Tải đường đi về máy nếu chưa có, rồi tính số liệu.
  Future<TrackSummary> summaryOf(String id);
  Future<int> moveInto(ActivityStore target);     // chuyển buổi đã xong của khách, trả số buổi
}
class Workspace { final SyncEngine? sync; }       // null khi là khách
```

- [ ] **Step 1: Viết test** với `FakeApi` giữ đúng quy tắc của API thật

```dart
test('kết thúc buổi thì tự tải lên, máy thứ hai thấy buổi đó', ...);
test('mất phản hồi rồi gửi lại không tạo bản trùng', ...);
test('mất mạng thì chờ, có mạng thì gửi; tắt app giữa chừng vẫn còn trong hàng đợi', ...);
test('điểm có sai số infinity gửi thành null và đọc về lại infinity', ...);
test('máy chủ từ chối buổi tập: buổi còn nguyên trên máy, uploadError có mã lỗi', () async {
  api.rejectNextPut('validation_failed');
  await engine.sync();
  expect((await store.watchFinished().first).single.uploadError, 'validation_failed');
  expect(await store.pointsOf(id), isNotEmpty);
});
test('một buổi bị từ chối không chặn các buổi sau', ...);
test('xóa khi buổi đang tải lên: cuối cùng máy chủ không còn buổi đó', ...);
test('máy này đổi tên, máy kia bật xếp hạng: giữ cả hai', ...);
test('máy kia xóa thì máy này mất theo', ...);
test('mở buổi chưa có đường đi: tải, lưu lại, lần sau mở được khi mất mạng', ...);
test('đồng bộ khi đang ghi không đụng tới buổi đang ghi', ...);
test('chuyển buổi của khách: đủ điểm, đúng id, chạy lại lần nữa không trùng', ...);
test('app tắt giữa lúc chuyển: không mất buổi nào', ...);     // ghi sang đích xong mới xóa ở nguồn
```

- [ ] **Step 2: Chạy** → FAIL. **Step 3: Viết `SyncEngine`** theo khung của QLCT (gửi hết hàng đợi, rồi nhận theo revision, chờ tăng dần tới 60 giây). Khác QLCT: nội dung đọc lúc gửi; buổi bị từ chối thì ghi `uploadError`, không xóa; bỏ `notices`. Kích hoạt khi `Outbox` có dòng mới, khi mở lại app, và khi đăng nhập. Thời gian chờ của `PUT` và `GET track` là 60 giây.
- [ ] **Step 4: Giao diện.** Cài đặt hiện trạng thái đồng bộ và nút `Đồng bộ ngay`. Nhật ký không tự tải đường đi; buổi chưa có thì để trống hình nhỏ. Chi tiết tải khi mở, lỗi mạng có nút thử lại. Buổi bị từ chối hiện: `Buổi này không tải lên được nên chỉ có trên máy này.` Sau đăng nhập, nếu khách có buổi: `Chuyển {n} buổi trên máy vào tài khoản?`, hai nút `Chuyển` và `Để sau`. Test cho từng trường hợp này.
- [ ] **Step 5: Chạy** → PASS. Thử tay với backend thật trong Docker: hai máy ảo, một tài khoản. **Commit** `feat(app): đồng bộ buổi tập`

---

### Task 8: Hàm so khớp

**Files:**
- Create: `backend/src/segments/geometry.ts`, `match.ts`, `build-segment.ts`
- Test: `backend/src/segments/match.spec.ts`, `build-segment.spec.ts`

**Interfaces:**
- Consumes: `AcceptedPoint`, `openStretches`, `openRanges`
- Produces:

```ts
export type SegmentPoint = [lat: number, lng: number, altitude: number | null];
export interface Effort { startedAtMs: number; finishedAtMs: number; elapsedS: number }
export function matchSegment(segment: SegmentPoint[], stretches: AcceptedPoint[][], sport: Sport): Effort[];
export function buildSegment(stretches: AcceptedPoint[][], fromM: number, toM: number):
  { points: SegmentPoint[]; lengthM: number } | 'segment_out_of_range' | 'segment_length_invalid';
```

- [ ] **Step 1: Viết test**, bộ sinh số ngẫu nhiên có hạt giống cố định, đường cong 1 km, chạy 3 m/s

```ts
it('đúng tuyến', ...);                         // 1 lần, 333 ± 2 giây
it('chính buổi đã tạo ra đoạn cũng được tính', ...);
it('ngược chiều, bỏ dở, vòng thêm 400 m', ...); // []
it('vòng khép kín: 3 vòng ra 3 lần, chạy ngược ra 0', ...);
it('nhiễu trôi 10 m: ít nhất 95 trên 100 buổi khớp, không buổi nào ra 2 lần', ...);
it('mất tín hiệu 45 giây thì loại, 29 giây thì nhận', ...);
it('đứng yên 60 giây có GPS không phải là mất tín hiệu', ...);
it('tạm dừng 120 giây cộng đủ vào thành tích', ...);   // 453 ± 2 giây
it('tạm dừng rồi đi tắt 400 m thì loại', ...);
it('không nối qua vùng riêng tư', ...);         // hai stretch, mỗi bên nửa đoạn → []
it('quá nhanh thì loại theo môn', ...);         // 8 m/s: chạy [], đạp xe 1 lần
it('đường chữ chi 80 m, tốc độ gấp đôi vẫn khớp', ...);
it('GPS rung quanh vạch đầu không ra hai lần', ...);
it('buildSegment: 299 m và 20.001 m bị từ chối', ...);
it('buildSegment: qua chỗ tạm dừng hoặc vùng riêng tư bị từ chối', ...);
it('20 km với 50.000 điểm xong dưới 2 giây', ...);
```

- [ ] **Step 2: Chạy** → FAIL. **Step 3: Viết mã** theo mục "Cách so khớp". `buildSegment` lưu đường đã làm mượt, bỏ bớt điểm gần nhau dưới 3 m; `lengthM` đo trên đường đó.
- [ ] **Step 4: Chạy** `npm test` → PASS. **Commit** `feat(backend): so khớp buổi tập với đoạn đường`

---

### Task 9: Tạo, tìm và xóa đoạn đường

**Files:**
- Create: `backend/prisma/migrations/20261230000000_segments/migration.sql`, `backend/src/segments/segments.controller.ts`, `segments.service.ts`, `segments.module.ts`, `segments.schemas.ts`
- Modify: `backend/prisma/schema.prisma`, `backend/src/app.module.ts`
- Test: `backend/test/segments.e2e-spec.ts`

**Interfaces:**
- Consumes: `buildSegment`, `unpackTrack`, `ActivitiesService`
- Produces: `SegmentsService {create, near, read, remove}`, bốn bảng còn lại của phần "Bảng dữ liệu máy chủ", `SegmentDetail` (bảng xếp hạng trống tới Task 10)

- [ ] **Step 1: Viết test**

```ts
it('tạo đoạn từ buổi của mình', ...);                 // chiều dài đúng, có một dòng match_jobs
it('buổi của người khác trả 404', ...);
it('gửi lại cùng id trả đoạn cũ; id của người khác trả 404', ...);
it('chạm vùng 200 m trả 409 segment_out_of_range dù app gửi lên', ...);
it('near trả đoạn trong 10 km, gần trước, tối đa 50', ...);    // 9,9 km có, 10,1 km không
it('near làm tròn 2 chữ số trước khi dùng', ...);
it('không trả id người tạo, email hay id buổi tập gốc', ...);  // tìm trong toàn bộ nội dung trả về
it('người tạo xóa được khi bảng chưa có ai khác', ...);
it('có người khác trên bảng thì 409 segment_in_use', ...);
it('người khác xóa trả 404', ...);
it('xóa tài khoản: đoạn còn, creatorName null, không ai xóa được', ...);
it('tên đoạn: 1 đến 60 ký tự, không có ký tự điều khiển', ...);
```

- [ ] **Step 2: Chạy** → FAIL. **Step 3: Viết mã.** Đoạn không lưu id buổi tập gốc. `POST` dùng `ThrottlerGuard` sẵn có, 10 lần mỗi 15 phút mỗi tài khoản. Xóa đoạn khóa dòng `FOR UPDATE` rồi mới kiểm tra, nên không chen được thành tích mới vào giữa.
- [ ] **Step 4: Chạy** → PASS. **Commit** `feat(backend): đoạn đường`

---

### Task 10: Xử lý nền và bảng xếp hạng

**Files:**
- Create: `backend/src/segments/match-worker.ts`, `backend/src/segments/leaderboard.ts`
- Modify: `backend/src/activities/activities.service.ts`, `segments.service.ts`, `backend/test/test-app.ts`
- Test: `backend/test/matching.e2e-spec.ts`, `leaderboard.e2e-spec.ts`

**Interfaces:**
- Consumes: `matchSegment`, `BackgroundTasks`
- Produces:

```ts
class MatchWorker { wake(): void; runOne(): Promise<boolean> }        // false khi hết việc
class ActivitiesService { efforts(userId, id): Promise<{ status: 'off' | 'pending' | 'done' | 'failed'; efforts: ... }> }
TestApp.runJobs(): Promise<void>                                      // gọi runOne tới khi hết
```

- [ ] **Step 1: Viết test**

```ts
it('hai người chạy cùng đoạn thấy đúng thứ hạng của nhau', ...);
it('đoạn mới tính cả các buổi đã có từ trước', ...);
it('buổi chưa bật xếp hạng không lên bảng; bật thì lên', ...);
it('tắt xếp hạng hoặc xóa buổi: thành tích mất ngay trong phản hồi đó', ...);
it('tắt xếp hạng khi việc đang tính: không ghi thành tích', ...); // dừng giữa so khớp và ghi bằng một promise
it('làm lại cùng một việc không nhân đôi', ...);
it('hai bộ xử lý chạy song song: mỗi việc làm một lần, không trùng thành tích', ...);
it('lỗi thì thử lại, sau 5 lần báo failed', ...);
it('máy chủ chết giữa chừng: hết 5 phút thì việc được làm lại', ...);
it('một buổi hỏng không chặn việc khác', ...);
it('mỗi người một dòng, lấy lần tốt nhất; bằng nhau thì ai đạt trước đứng trên', ...);
it('người hạng 60 thấy 50 người đầu và hạng của mình', ...);
it('bảng chỉ có tên, thành tích, ngày; không có giờ', ...);
it('buổi lúc 23:30 giờ Việt Nam ghi đúng ngày', ...);
it('myEfforts có từng lần của mình, không có của người khác', ...);
it('đổi tên hiển thị thì bảng đổi theo', ...);
it('xóa tài khoản khi việc đang ghi thành tích: xóa thành công, không khóa chéo', ...);
```

- [ ] **Step 2: Chạy** → FAIL. **Step 3: Viết bộ xử lý.** Nhận việc:

```sql
UPDATE match_jobs SET attempts = attempts + 1, run_after = now() + interval '5 minutes'
WHERE id = (SELECT id FROM match_jobs WHERE attempts < 5 AND run_after <= now()
            ORDER BY run_after, id LIMIT 1 FOR UPDATE SKIP LOCKED)
RETURNING *;
```

  Xong thì xóa dòng. Lỗi thì đặt `run_after` sau 10 giây, 1 phút, 5 phút, 15 phút. Hỏi việc mỗi 5 giây, và ngay sau khi có việc mới. Việc đã lỗi hẳn được giữ lại để báo `failed`, và bị xóa khi buổi đó có việc mới. Ghi kết quả từng cặp buổi và đoạn trong một giao dịch: khóa dòng người dùng trước bằng `FOR KEY SHARE` (cùng thứ tự với lệnh xóa tài khoản nên không khóa chéo), rồi `SELECT ... WHERE a.ranked AND a.deleted_at IS NULL FOR UPDATE OF a FOR KEY SHARE OF s`, không còn dòng nào thì bỏ qua; xóa thành tích cũ của cặp, rồi thêm mới.
- [ ] **Step 4: Thêm việc trong cùng giao dịch** với tải buổi lên có `ranked`, bật `ranked`, và tạo đoạn. Tắt `ranked` hoặc xóa buổi thì xóa thành tích và việc đang chờ trong giao dịch đó.
- [ ] **Step 5: Viết bảng xếp hạng** bằng một câu SQL: `DISTINCT ON (user_id)` lấy lần tốt nhất, `row_number()` theo `elapsed_s, finished_at`, lọc hạng tới 50 hoặc là người đang xem.
- [ ] **Step 6: Chạy** → PASS. **Commit** `feat(backend): tính thành tích và bảng xếp hạng`

---

### Task 11: Bật xếp hạng và tạo đoạn trong Chi tiết

**Files:**
- Create: `app/lib/segments/segment_api.dart`, `app/lib/screens/new_segment_screen.dart`
- Modify: `app/lib/screens/detail_screen.dart`, `app/lib/widgets/profile_chart.dart`, `app/test/support/fake_api.dart`
- Test: `app/test/screens/new_segment_screen_test.dart`, `detail_screen_test.dart`, `app/test/widgets/profile_chart_test.dart`

**Interfaces:**
- Consumes: `openRanges`, `ActivityStore.setRanked`, `watchPending`, API ở Task 9 và 10
- Produces:

```dart
class SegmentApi {
  SegmentApi(ApiClient api);
  Future<ActivityEfforts> effortsOf(String activityId);
  Future<SegmentDetail> create({required String id, required String activityId, required String name, required double fromM, required double toM});
  Future<List<SegmentSummary>> near(double lat, double lng);     // tự làm tròn 2 chữ số
  Future<SegmentDetail> read(String id);  Future<void> delete(String id);
}
class ProfileChart { const ProfileChart({required summary, required sport, OpenRange? selection, List<OpenRange>? open}); } // tô mờ ngoài open
```

- [ ] **Step 1: Viết test**

```dart
appTest('khách không thấy công tắc xếp hạng', ...);
appTest('công tắc mặc định tắt; buổi GPX bị khóa kèm lý do', ...);
appTest('bật xếp hạng: Đang tính thành tích, rồi hiện từng lần theo đoạn', ...);
appTest('tắt xếp hạng khi mất mạng: nói thành tích còn trên bảng', ...);
appTest('tính lỗi thì nói rõ, không quay mãi', ...);
appTest('tạo đoạn: vùng riêng tư tô mờ, không chọn được', ...);
appTest('dưới 300 m, trên 20 km hoặc qua chỗ tạm dừng: nút tạo tắt và nói lý do', ...);
appTest('buổi không có độ cao vẫn tạo được đoạn', ...);
appTest('buổi chưa tải lên: nút tạo chờ tải xong', ...);
appTest('mất phản hồi khi tạo, bấm lại không tạo hai đoạn', ...);   // giữ nguyên id
appTest('trình đọc màn hình chỉnh được hai đầu', ...);
appTest('không tràn ở màn nhỏ, chữ to', ...);
```

- [ ] **Step 2: Chạy** → FAIL. **Step 3: Viết giao diện.** Hai đầu dùng `RangeSlider` của Flutter đặt ngay dưới biểu đồ, cùng chiều rộng, nên có sẵn hỗ trợ trình đọc màn hình. Hỏi thành tích mỗi 3 giây khi `pending` và màn đang mở, dừng sau 1 phút. Câu cố định:
  - Bật xếp hạng: `Người khác thấy tên hiển thị, thành tích và ngày. Không ai thấy đường chạy của bạn.`
  - Tắt khi mất mạng: `Chưa gửi được. Thành tích vẫn còn trên bảng cho tới khi có mạng.`
  - Tạo đoạn: `Mọi người dùng Triền sẽ thấy hình dạng và vị trí đoạn này. Tạo xong không sửa được đường đi.`
- [ ] **Step 4: Chạy** → PASS. **Commit** `feat(app): bật xếp hạng và tạo đoạn đường`

---

### Task 12: Tab Đoạn đường và bảng xếp hạng

**Files:**
- Create: `app/lib/screens/segments_screen.dart`, `segment_screen.dart`
- Modify: `app/lib/app/shell.dart`, `app/lib/app/format.dart`, `app/lib/recording/location_source.dart`, `app/test/support/fake_source.dart`, `app/test/shell_test.dart`
- Test: `app/test/screens/segments_screen_test.dart`, `segment_screen_test.dart`, `app/test/format_test.dart`

**Interfaces:**
- Consumes: `SegmentApi`, `RibbonView`, `TrackSummary`
- Produces: `LocationSource.current() → Future<TrackPoint>`, `String formatHeading(double degrees)`

- [ ] **Step 1: Viết test**

```dart
test('hướng đi', () { expect(formatHeading(0), 'bắc'); expect(formatHeading(50), 'đông bắc'); expect(formatHeading(350), 'bắc'); });
appTest('tab thứ tư là ĐOẠN ĐƯỜNG; Dữ liệu chỉ còn trong Cài đặt', ...);
appTest('khách: giải thích và mời đăng nhập, không gọi mạng, không xin vị trí', ...);
appTest('chỉ xin vị trí khi bấm Tìm quanh đây', ...);
appTest('danh sách gần trước, có khoảng cách và hướng', ...);  // '1,2 km về hướng đông bắc'
appTest('vị trí gửi đi chỉ có 2 chữ số thập phân', ...);       // đọc log của FakeApi
appTest('không có quyền, không có đoạn nào, mất mạng: mỗi trường hợp một màn', ...);
appTest('bảng xếp hạng tô đậm dòng của mình; ngoài 50 thì có dòng riêng ở cuối', ...);
appTest('hiện từng lần chạy của mình, chạm mở buổi tập', ...);
appTest('đoạn không còn người tạo thì không hiện tên', ...);
appTest('xóa đoạn cần xác nhận; có người khác thì nói lý do', ...);
appTest('hai màn không tràn ở màn nhỏ, chữ to', ...);
```

- [ ] **Step 2: Chạy** → FAIL. **Step 3: Viết hai màn hình.** Khoảng cách và hướng tính trên máy bằng vị trí thật; máy chủ chỉ nhận vị trí đã làm tròn. Dải 3D của đoạn dựng bằng `TrackSummary.of` với điểm cách nhau 10 giây, để bộ lọc tốc độ không bỏ điểm nào. Hạng ghi bằng chữ số, không chỉ bằng màu.
- [ ] **Step 4: Chạy** → PASS. Chụp ảnh sáng và tối, so với `DESIGN.md`. **Commit** `feat(app): tab đoạn đường và bảng xếp hạng`

---

### Task 13: Dữ liệu mẫu, đo tốc độ và hoàn thiện

**Files:**
- Create: `backend/scripts/seed-demo.ts`, `backend/README.md`, `app/integration_test/sync_test.dart`
- Modify: `README.md`, `docs/images/`

- [ ] **Step 1: Dữ liệu mẫu.** `npm run seed:demo` tạo 200 người, 5.000 buổi, 40 đoạn, sinh bằng công thức, không dùng đường chạy thật của ai. Chỉ chạy khi tên database kết thúc bằng `_demo`, vì lệnh xóa dữ liệu cũ.
- [ ] **Step 2: Đo và ghi lại** thời gian giữa và p95 của: so khớp một buổi, tạo đoạn mới, `GET /segments/{id}`, `GET /segments?near=`. Chạy `EXPLAIN ANALYZE` để xác nhận câu lọc ứng viên dùng chỉ mục GiST. Ghi số thật cùng cấu hình máy. Một buổi mất trên 1 giây thì tìm nguyên nhân trước khi xong task.
- [ ] **Step 3: Thử trọn luồng trên máy ảo với backend trong Docker**

| Việc | Đạt khi |
|---|---|
| Tài khoản A phát `sample_ridge.gpx` tốc độ 1, B phát tốc độ 2, cả hai bật xếp hạng | A tạo đoạn; B đứng trên A; cả hai thấy đúng hạng của nhau. Tốc độ 3 vượt 7 m/s nên không dùng |
| B tắt xếp hạng | B biến mất khỏi bảng của A |
| Tắt mạng, ghi một buổi, bật mạng | Buổi tự tải lên |
| Buộc dừng app khi đang tải lên | Mở lại thì gửi tiếp, máy chủ chỉ có một bản |
| Cài đè lên bản APK chặng 1 đang có buổi tập | Không mất buổi nào |
| Xóa tài khoản A | Đoạn còn, không còn tên A |

- [ ] **Step 4: README.** Sơ đồ kiến trúc, chạy bằng một lệnh Docker Compose, ảnh các màn mới, cách so khớp, số đo ở Step 2, giới hạn, phần lấy từ QLCT. Sửa câu "Dữ liệu nằm trên máy, không cần tài khoản".
- [ ] **Step 5: Kiểm tra cuối.** Backend: `typecheck`, `lint`, `test`, `test:e2e`. App: `flutter analyze`, `flutter test`, `flutter build apk --release`. Tất cả thành công. **Commit** `docs: README và thử nghiệm chặng 2`

## Hoàn thành khi

- Hai tài khoản chạy cùng một đoạn thấy đúng thứ hạng của nhau.
- Người chưa đăng nhập dùng app như chặng 1, không gọi mạng.
- Có sơ đồ kiến trúc, số đo tốc độ, và hướng dẫn chạy bằng Docker Compose.
