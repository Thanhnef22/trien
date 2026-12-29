# Triền: app chạy bộ GPS có xếp hạng theo đoạn đường

Trạng thái: **đã duyệt ngày 27/12/2026**. Chủ dự án đã chọn: app chạy bộ theo giao diện Ribbon Relief, có backend, tính năng chính của backend là xếp hạng. Mục ghi *(đề xuất)* là lựa chọn của người thiết kế.

## 1. Mục tiêu

Dự án thứ hai trong CV, bên cạnh QLCT. Nó phải cho thấy những kỹ năng QLCT chưa có: ghi GPS chạy nền, xử lý dữ liệu nhiễu, tự vẽ đồ họa 3D, truy vấn địa lý và so khớp đường đi.

**Chặng 1: app chạy hoàn chỉnh trên máy, không cần mạng**
- Ghi buổi chạy, đạp xe, leo núi, kể cả khi tắt màn hình; khôi phục khi app bị tắt.
- Xem lại bằng dải địa hình 3D, thống kê buổi tập và tháng.
- Nhập và xuất GPX.

**Chặng 2: backend**
- Tài khoản, sao lưu và đồng bộ buổi tập.
- Tạo đoạn đường, tự tính giờ, bảng xếp hạng.

Mỗi chặng có kế hoạch riêng. Xong chặng 1 là có bản demo được.

**Không làm:** iOS (cần máy Mac), bản đồ nền (đổi ở [chặng 3](2026-12-29-trien-chang-3-design.md)), nhịp tim, kết bạn, bình luận, dẫn đường theo tuyến, dự báo thời tiết.

**Coi là thất bại nếu:** mất buổi tập đang ghi; người khác xem được đường chạy riêng tư; cùng một buổi chạy bị tính hai lần trên bảng xếp hạng; giao diện trông như mẫu có sẵn.

## 2. Các phương án đã xem xét

**Tính năng chính của backend**

| Phương án | Đánh đổi | Kết quả |
|---|---|---|
| **Xếp hạng theo đoạn đường** | Kỹ năng địa lý mới; so khớp khó, cần test kỹ | **Chủ dự án chọn** |
| Xem trực tiếp | WebSocket; cần thêm trang web có bản đồ và hai thiết bị để demo | Không chọn |
| Chỉ sao lưu | Nhanh, nhưng lặp lại QLCT | Không chọn |

**Vẽ dải 3D** *(đề xuất)*

| Phương án | Đánh đổi | Kết quả |
|---|---|---|
| **`CustomPainter`** | Đúng thiết kế, nhẹ; phải tự tính phép chiếu và ánh sáng | Chọn |
| Thư viện 3D | Xoay tự do; app nặng, khó đúng nét giấy | Không chọn |
| Đường kẻ trên bản đồ | Nhanh; mất điểm khác biệt | Không chọn |

**So khớp đoạn đường** *(đề xuất)*

| Phương án | Đánh đổi | Kết quả |
|---|---|---|
| **PostGIS lọc ứng viên, TypeScript kiểm tra chi tiết** | Lọc nhanh bằng chỉ mục, phần khó là hàm thuần dễ test | Chọn |
| Toàn bộ bằng SQL | Một nơi xử lý; khó đọc, khó test việc chạy nhiều vòng | Không chọn |
| Map-matching theo dữ liệu đường | Chính xác nhất; phải vận hành thêm dịch vụ và dữ liệu bản đồ | Không chọn |

## 3. Kiến trúc

```text
app/ (Flutter, Android)
  GPS -> bộ lọc -> SQLite (Drift) -> màn hình
                      |
                      v  (chặng 2, chỉ khi đã đăng nhập)
                 SyncEngine --HTTPS--> backend/ (NestJS) -> PostgreSQL + PostGIS
                                                              ^
                                             bộ xử lý việc nền: so khớp
```

- Mã đặt ở `trien/app` và `trien/backend`, chung một repo.
- App: Flutter 3.47, `drift`, `geolocator`, giao diện tiếng Việt, sáng và tối. Theo cách tổ chức của QLCT, không thêm thư viện quản lý trạng thái.
- Backend: Node.js 22, NestJS 12, Prisma 7, PostgreSQL 17 kèm PostGIS, Docker Compose, Mailpit.
- Mang từ QLCT sang rồi chỉnh lại: đăng ký, xác minh email, phiên đăng nhập, đặt lại mật khẩu, xóa tài khoản, định dạng lỗi, giới hạn tần suất, SyncEngine. README ghi rõ phần này lấy từ QLCT.
- Prisma không hỗ trợ kiểu hình học: các cột đó khai báo `Unsupported`, truy vấn bằng SQL có tham số.

## 4. Ghi buổi tập

**Trạng thái:** `recording` ⇄ `paused` → `finished`. Mỗi lúc chỉ có một buổi chưa kết thúc.

- Bắt đầu yêu cầu quyền vị trí chính xác và quyền thông báo. Bị từ chối thì giải thích và mở cài đặt; không ghi khi chỉ có vị trí gần đúng.
- `geolocator` chạy với foreground service và thông báo thường trực, nên không cần quyền vị trí "luôn luôn".
- Mỗi điểm được ghi vào SQLite ngay khi nhận, trước khi cập nhật màn hình. Tắt đột ngột mất tối đa điểm đang nhận.
- Mở app mà còn buổi dang dở: hỏi **Tiếp tục**, **Kết thúc và lưu**, **Xóa**. Khoảng thời gian app bị tắt tính là tạm dừng.
- Mỗi lần tiếp tục mở một chặng mới (`leg`). Không cộng quãng đường nối giữa hai chặng.
- Giữ nút 1 giây để kết thúc. Buổi dưới 100 m hoặc dưới 1 phút: hỏi có lưu không.
- Mất tín hiệu GPS trên 10 giây: hiện "Đang tìm GPS", đồng hồ vẫn chạy.

**Lọc điểm** *(ngưỡng đề xuất, đặt chung một chỗ để chỉnh sau khi thử thật)*

| Bước | Quy tắc |
|---|---|
| Độ chính xác | Bỏ điểm có sai số trên 25 m |
| Thời gian | Bỏ điểm không mới hơn điểm trước |
| Nhảy điểm | Bỏ nếu tốc độ suy ra vượt 12 m/s (chạy), 30 m/s (đạp xe), 6 m/s (leo núi) |
| Đứng yên | Chỉ cộng quãng đường khi đã cách điểm tính gần nhất ít nhất 5 m; đi chậm hơn 0,5 m/s thì phải rời xa 20 m |
| Độ cao | Trung vị 5 điểm, rồi trung bình trong 50 m đường đi |
| Tổng leo | Chỉ cộng khi thay đổi từ 3 m trở lên |

Điểm gốc luôn được lưu cùng sai số. Số liệu tính lại được khi đổi quy tắc. Bộ lọc là hàm thuần, không gọi GPS hay database.

Android có thể trả độ cao theo ellipsoid thay vì mực nước biển. Kế hoạch chặng 1 phải kiểm tra tùy chọn mực nước biển của `geolocator`; máy không hỗ trợ thì vẫn hiển thị chênh lệch, vốn không bị ảnh hưởng.

**Thời gian:** `moving` là tổng thời gian các chặng, dùng tính pace. `elapsed` là từ lúc bắt đầu đến lúc kết thúc, dùng cho xếp hạng.

## 5. Dữ liệu trên máy

| Bảng | Cột chính |
|---|---|
| `activities` | `id` UUID, `sport` (run/ride/hike), `name`, `status`, `started_at`, `ended_at`, `distance_m`, `moving_ms`, `elapsed_ms`, `ascent_m`, `source` (recorded/gpx), `ranked` |
| `track_points` | `activity_id`, `seq`, `leg`, `lat`, `lng`, `altitude`, `accuracy`, `recorded_at` |

- Số liệu tổng được tính khi kết thúc và lưu lại, để Nhật ký và Tháng không phải đọc mọi điểm.
- Buổi tập thuộc ngày địa phương lúc bắt đầu.
- Tên mặc định theo buổi trong ngày, ví dụ "Chạy buổi sáng"; sửa được.

**GPX:** đọc GPX 1.0 và 1.1, mỗi `trkseg` là một chặng. Tệp tối đa 20 MB. Thiếu độ cao thì dải phẳng; thiếu thời gian thì từ chối và nói rõ lý do. Tệp hỏng không được ghi dở dữ liệu. Nhập lại đúng buổi đã có (cùng giờ bắt đầu và số điểm) thì báo trùng. Xuất GPX 1.1 qua hộp thoại chia sẻ của Android.

## 6. Giao diện

Theo `DESIGN.md` của Ribbon Relief. Thay đổi so với mẫu:
- SF Pro không được phép đi kèm app Android: dùng Barlow Condensed, Inter, JetBrains Mono, đều có tiếng Việt và giấy phép OFL.
- Đổi tên, nội dung và biểu tượng. README ghi nguồn tham khảo giao diện.
- Thẻ thời tiết trên Hôm nay thay bằng tổng quãng đường tuần này.

| Màn hình | Nội dung |
|---|---|
| Hôm nay | Dải 3D buổi gần nhất, quãng đường, leo, thời gian, pace, tổng tuần |
| Đang ghi | Quãng đường, thời gian, pace, trạng thái GPS, tạm dừng, giữ để kết thúc |
| Nhật ký | Dải 7 ngày, danh sách buổi tập kèm dải nhỏ |
| Chi tiết | Dải kéo xoay được, bốn số liệu, biểu đồ độ cao trải phẳng, pace từng km, đổi tên, xóa, xuất GPX |
| Tháng | Lưới cột 3D theo ngày, tổng tháng, tỉ lệ từng môn |
| Tab thứ tư | Chặng 1: Dữ liệu (nhập GPX, chế độ sáng tối). Chặng 2: Đoạn đường; phần Dữ liệu chuyển vào nút Cài đặt trên Hôm nay |

**Dải 3D**
- Đổi tọa độ sang mét quanh tâm buổi tập, rút còn tối đa 200 đoạn, chiếu nghiêng hệ số 0,42, vẽ từ xa đến gần.
- Biên độ độ cao tối thiểu 30 m, để đường bằng không bị phóng thành núi.
- Các chặng được vẽ rời, không có vách nối giả.
- Phép chiếu, sắp thứ tự và màu là hàm thuần. Hình chỉ tính lại khi dữ liệu hoặc góc xoay đổi. Mục tiêu 60 khung hình/giây khi xoay.
- Có nhãn cho trình đọc màn hình. Tôn trọng cài đặt giảm chuyển động.

Mọi màn hình có trạng thái trống, đang tải và lỗi. Chữ phóng to 1,3 lần không bị cắt.

## 7. Tài khoản và đồng bộ

- Tài khoản là tùy chọn. Chặng 1 vẫn dùng đủ khi chưa đăng nhập.
- Như QLCT, mỗi tài khoản có tệp SQLite riêng, thêm một tệp cho khách. Khi đăng nhập mà có buổi của khách, app hỏi có chuyển vào tài khoản không.
- Không cho đăng nhập hoặc đăng xuất khi đang ghi. Đăng xuất khi còn buổi chưa tải lên thì cảnh báo.
- Chỉ buổi `finished` được tải lên. Đường đi không đổi sau khi kết thúc; chỉ `name` và `ranked` sửa được. Hai máy cùng sửa thì lần đến máy chủ sau thắng.
- `GET /v1/sync` trả thông tin buổi tập theo `revision`. Đường đi tải riêng khi mở buổi tập, rồi lưu lại trên máy.

## 8. Đoạn đường và xếp hạng

**Tạo đoạn:** trong Chi tiết, người dùng kéo hai đầu trên biểu đồ độ cao, đặt tên. Đoạn dài 300 m đến 20 km, có chiều đi, gắn với một môn, và nằm trong một chặng liên tục. Tạo xong không sửa đường đi. Người tạo chỉ xóa được khi chưa có ai khác trên bảng.

**Riêng tư**
- `ranked` mặc định tắt; bật cho từng buổi. Chỉ buổi đã bật mới được so khớp.
- Bỏ mọi điểm trong bán kính 200 m quanh điểm đầu và điểm cuối buổi tập trước khi so khớp hoặc tạo đoạn. Đường đi bị tách tại đó, không so khớp xuyên qua vùng bị cắt. Màn hình tạo đoạn tô mờ vùng này, máy chủ kiểm tra lại.
- Người khác thấy: tên hiển thị (hỏi riêng khi đăng ký, không bắt buộc là tên thật), thành tích, ngày. Không thấy đường chạy, giờ trong ngày, email.
- Tắt `ranked` hoặc xóa buổi thì thành tích biến mất ngay trong cùng giao dịch database.
- Xóa tài khoản xóa buổi tập và thành tích. Đoạn đã tạo được giữ lại, không còn tên người tạo; hộp xác nhận nói rõ điều này.

**So khớp**
1. PostGIS chọn các cặp buổi tập và đoạn cùng môn, có đường nằm gần nhau, bằng chỉ mục GiST.
2. Tìm mọi lần đi qua điểm đầu trong 25 m, rồi lần qua điểm cuối đầu tiên sau đó thỏa bước 4. Nhờ vậy đoạn khép kín, có điểm đầu trùng điểm cuối, vẫn tính đúng.
3. Lấy mẫu đoạn mỗi 20 m. Ít nhất 95% mẫu phải có đường chạy trong 25 m và **đúng thứ tự**; chạy ngược chiều không tính.
4. Độ dài phần chạy lệch không quá 15% so với đoạn, để loại đường vòng.
5. Giờ qua hai đầu được nội suy giữa hai điểm GPS. Thành tích dùng `elapsed`, nên tạm dừng không làm đẹp kết quả.
6. Loại lần có khoảng mất tín hiệu trên 30 giây khi không tạm dừng, hoặc tốc độ trung bình vượt 7 m/s (chạy), 20 m/s (đạp xe), 4 m/s (leo núi).

Chạy nhiều vòng tạo nhiều lần tính giờ. Bảng xếp hạng lấy lần tốt nhất của mỗi người; bằng nhau thì ai đạt trước đứng trên. Bảng trả 50 người đầu cùng vị trí của người đang xem.

Buổi nhập từ GPX không được xếp hạng, vì tệp dễ sửa. App gửi nguồn này nên chỉ ngăn gian lận thông thường, không ngăn người cố tình giả API; README nêu rõ giới hạn.

**Xử lý nền**
- Tải buổi lên, bật `ranked`, hoặc tạo đoạn sẽ thêm việc vào bảng `match_jobs` trong cùng giao dịch.
- Bộ xử lý lấy việc bằng `FOR UPDATE SKIP LOCKED`. Lỗi thì thử lại tối đa 5 lần, giãn cách tăng dần, sau đó ghi lỗi.
- Làm lại một việc thay thế kết quả cũ trong một giao dịch, nên không nhân đôi thành tích. Trước khi ghi, kiểm tra lại buổi tập vẫn còn và vẫn bật `ranked`.
- App hiện "Đang tính thành tích" cho tới khi xong. Không dùng Redis.

## 9. API và dữ liệu máy chủ

Bảng mới ngoài phần tài khoản: `activities` (kèm `revision`, `deleted_at`), `activity_tracks` (điểm gốc và `geometry(MultiLineString, 4326)` đã cắt vùng riêng tư), `segments`, `segment_efforts`, `match_jobs`.

| Đường dẫn | Việc |
|---|---|
| `PUT /v1/activities/{id}` | Tạo buổi tập kèm đường đi; gửi lại an toàn |
| `PATCH /v1/activities/{id}` | Sửa `name`, `ranked` |
| `DELETE /v1/activities/{id}` | Xóa |
| `GET /v1/activities/{id}/track` | Đường đi, chỉ chủ buổi tập |
| `GET /v1/activities/{id}/efforts` | Thành tích của buổi tập, chỉ chủ buổi tập |
| `GET /v1/sync?since=` | Thay đổi từ mốc đã có |
| `POST /v1/segments` | Tạo đoạn từ một buổi tập và khoảng đã chọn |
| `GET /v1/segments?near=` | Đoạn trong 10 km quanh vị trí, tối đa 50 |
| `GET /v1/segments/{id}` | Đoạn và bảng xếp hạng |
| `DELETE /v1/segments/{id}` | Xóa theo quy tắc ở mục 8 |

- Mọi đường dẫn trên cần đăng nhập. Truy cập buổi tập của người khác trả 404.
- Tối đa 50.000 điểm và 10 MB sau giải nén mỗi buổi. Máy chủ kiểm tra tọa độ, thứ tự thời gian và tự tính lại quãng đường, không tin số app gửi.
- `near` làm tròn khoảng 1 km trước khi gửi và không ghi vào nhật ký máy chủ.

## 10. Kiểm thử

**Chặng 1**
- Hàm thuần: bộ lọc, số liệu, đọc và ghi GPX, phép chiếu dải.
- Database: khôi phục buổi dang dở, tạm dừng và tiếp tục.
- Giao diện: từng màn hình với dữ liệu, trống, lỗi; so ảnh cho dải 3D.
- Máy ảo Android: phát lại một tuyến, tắt màn hình, buộc dừng rồi mở lại.

**Chặng 2**
- So khớp: đúng, ngược chiều, đi vòng, bỏ dở, nhiều vòng, nhiễu 10 m, mất tín hiệu, có tạm dừng.
- API với PostGIS thật: quyền riêng tư giữa hai tài khoản, gửi lại, tắt `ranked` khi việc đang chạy.
- Dữ liệu mẫu: 200 người, 5.000 buổi tập. Ghi thời gian thực đo của so khớp và bảng xếp hạng vào README.

GitHub Actions chạy toàn bộ trừ phần máy ảo.

**Chủ dự án cần tự thử:** một buổi ngoài trời ít nhất 30 phút trên điện thoại thật, tắt màn hình. Máy ảo không kiểm chứng được độ chính xác GPS và việc hãng máy tự tắt app nền.

## 11. Hoàn thành khi

- Chặng 1: ghi, khôi phục, xem lại, nhập và xuất đều chạy trên máy ảo; có APK cài được và README có ảnh màn hình.
- Chặng 2: hai tài khoản chạy cùng một đoạn thấy đúng thứ hạng của nhau; có sơ đồ kiến trúc và hướng dẫn chạy bằng Docker Compose.

Đưa backend lên máy chủ thật có thể tốn phí, nên là quyết định riêng của chủ dự án sau chặng 2.
