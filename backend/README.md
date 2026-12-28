# Backend của Triền

API NestJS cho tài khoản, đồng bộ buổi tập, đoạn đường và bảng xếp hạng. Dữ liệu nằm trong PostgreSQL có PostGIS.

## Chạy

Chỉ cần Docker:

```powershell
docker compose --profile full up -d --wait
```

- API: `http://localhost:3001/v1`, tài liệu API: `http://localhost:3001/docs`
- Thư gửi đi (mã xác nhận) xem ở Mailpit: `http://localhost:8026`

Để sửa code, cần thêm Node.js 22.12 trở lên. Nếu API trong Docker đang chạy thì dừng nó trước, vì hai bên dùng chung cổng 3001.

```powershell
docker compose up -d --wait
Copy-Item .env.example .env
npm ci
npm run db:generate
npm run db:deploy
npm run start:dev
```

## Kiểm tra

```powershell
npm run typecheck
npm run lint
npm test
npm run test:e2e
```

`test:e2e` gọi API đầy đủ trên PostGIS thật, chỉ thay phần gửi thư. Nó xóa dữ liệu nên chỉ nhận database có tên kết thúc bằng `_test`.

## Dữ liệu mẫu

```powershell
npm run seed:demo
```

Lệnh tạo 200 người, 5.000 buổi và 40 đoạn trong database riêng `trien_demo`, rồi đo tốc độ. Mất khoảng 3 phút. Thêm `-- --measure` để chỉ đo lại. Đường chạy sinh bằng công thức, không lấy của ai.

Muốn xem dữ liệu này trong app, trỏ `DATABASE_URL` trong `.env` tới `trien_demo`, chạy API, rồi đăng nhập bằng `demo001@example.com`. Mật khẩu nằm ở đầu tệp [seed-demo.ts](scripts/seed-demo.ts).

## Thư mục

| Thư mục | Việc |
|---|---|
| `src/auth`, `src/users`, `src/mail` | Tài khoản, phiên đăng nhập, mã qua email |
| `src/activities`, `src/sync` | Lưu buổi tập, trả thay đổi theo số thứ tự |
| `src/track` | Lọc điểm GPS và che vùng riêng tư, cùng kết quả với app |
| `src/segments` | Đoạn đường, so khớp, bảng xếp hạng |
| `prisma/migrations` | Bảng dữ liệu, viết SQL bằng tay |

## Quyền riêng tư

- Buổi tập của người khác trả 404, giống hệt buổi không tồn tại.
- Bảng xếp hạng chỉ có tên hiển thị, thành tích và ngày.
- Nhật ký không ghi tọa độ, email hay nội dung gửi lên.
- Xóa tài khoản thì xóa buổi tập và thành tích. Đoạn đường đã tạo vẫn còn, không kèm tên.

Phần tài khoản, gửi thư, giới hạn tần suất và cấu hình chép từ backend của QLCT, một dự án khác của cùng tác giả, rồi sửa lại.
