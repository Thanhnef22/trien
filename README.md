# Triền

App Android ghi buổi chạy, đạp xe và leo núi bằng GPS, rồi dựng đường đi thành **dải địa hình 3D**. Tạo một đoạn đường, ai chạy qua cũng được tự tính giờ và xếp hạng.

App viết bằng Flutter, phần 3D tự vẽ bằng `CustomPainter`. Backend viết bằng NestJS và PostGIS.

Không có tài khoản vẫn ghi và xem lại buổi tập như thường. Khi đó dữ liệu chỉ nằm trên máy và app không gọi mạng. Tài khoản chỉ cần để sao lưu, đồng bộ và xếp hạng.

| Hôm nay | Đang ghi | Chi tiết | Tháng |
|---|---|---|---|
| ![Hôm nay](docs/images/today.png) | ![Đang ghi](docs/images/recording.png) | ![Chi tiết](docs/images/detail.png) | ![Tháng](docs/images/month.png) |

| Tìm đoạn đường | Bảng xếp hạng | Bảng xếp hạng, chế độ tối | Tạo đoạn đường |
|---|---|---|---|
| ![Tìm đoạn đường](docs/images/segments.png) | ![Bảng xếp hạng](docs/images/segment.png) | ![Bảng xếp hạng tối](docs/images/segment-dark.png) | ![Tạo đoạn đường](docs/images/new-segment.png) |

| Nhật ký | Hôm nay, chế độ tối | Chi tiết, chế độ tối |
|---|---|---|
| ![Nhật ký](docs/images/logbook.png) | ![Hôm nay tối](docs/images/today-dark.png) | ![Chi tiết tối](docs/images/detail-dark.png) |

Tên người và đường chạy trong ảnh là dữ liệu mẫu.

## Tính năng

- Ghi buổi tập cả khi tắt màn hình hoặc chuyển sang app khác. Có tạm dừng, tiếp tục.
- Mỗi điểm GPS được lưu ngay. App bị tắt giữa chừng thì mở lại có thể ghi tiếp.
- Dải 3D xoay được, biểu đồ độ cao, pace từng km.
- Thống kê tuần và tháng, mỗi ngày là một cột 3D.
- Tạo video dọc 8 giây với dải 3D xoay một vòng để chia sẻ. Không có bản đồ, tên buổi hay ngày giờ, và bỏ 200 m quanh hai đầu.
- Nhập và xuất GPX. Nhập trùng thì báo.
- Đăng nhập để sao lưu và đồng bộ nhiều máy. Mất mạng vẫn ghi được, có mạng thì tự gửi.
- Tạo đoạn đường từ buổi tập, tìm đoạn quanh chỗ đang đứng, xem bảng xếp hạng.
- Đua với kỷ lục của chính mình ngay lúc đang chạy qua đoạn đường: app hiện và đọc bạn đang nhanh hay chậm hơn bao nhiêu giây. Không cần mạng.
- Đọc thời gian mỗi km bằng giọng tiếng Việt có sẵn của máy.
- Bản đồ đường phố và địa hình của [OpenGIS.VN](https://maps.opengis.vn). Mặc định tắt, vì tải bản đồ là cho máy chủ đó biết khu vực bạn xem.
- Buổi tập mặc định riêng tư. Chỉ buổi tự bật xếp hạng mới lên bảng, và người khác chỉ thấy tên hiển thị, thành tích, ngày.
- Giao diện sáng và tối, dùng được với trình đọc màn hình và chữ phóng to.

## Chạy thử

Backend chỉ cần Docker. Lệnh này chạy PostGIS, API và hộp thư thử:

```powershell
docker compose -f backend/docker-compose.yml --profile full up -d --wait
```

Thư chứa mã xác nhận xem ở `http://localhost:8026`. Chi tiết và dữ liệu mẫu ở [backend/README.md](backend/README.md).

App cần Flutter 3.47.4 và Android SDK 37. Bản debug trên máy ảo tự gọi API ở máy tính. Không chạy backend thì app vẫn dùng được khi chưa đăng nhập.

```powershell
cd app
flutter pub get
flutter run
```

Máy ảo không tự di chuyển. Lệnh sau phát một vòng mẫu 5 km (đường tưởng tượng) vào GPS của máy ảo, nhanh gấp 3. Lệnh cần có `adb` trong `PATH`.

```powershell
dart run tool/replay_gpx.dart tool/sample_ridge.gpx 3
```

Kiểm tra:

```powershell
flutter analyze
flutter test
flutter test test_server
flutter test integration_test
```

`test_server` cho hai "điện thoại" chạy cùng một đoạn trên backend thật, nên cần lệnh Docker ở trên. `integration_test` cần máy ảo hoặc điện thoại đang kết nối. Ảnh chuẩn của dải 3D chỉ so trên Windows, vì mỗi hệ điều hành vẽ chữ hơi khác.

## Cách hoạt động

```mermaid
flowchart LR
  GPS[GPS của Android] --> C[RecordingController]
  C -->|lưu từng điểm| DB[(SQLite)]
  C --> F[TrackAccumulator<br/>lọc điểm]
  F --> R[Màn hình ghi]
  GPX[Tệp GPX] <--> DB
  DB --> S[TrackSummary<br/>quãng đường, leo, pace]
  S --> V[Dải 3D, biểu đồ, thống kê]
  DB <-->|hàng đợi, khi đã đăng nhập| Y[SyncEngine]
  Y <-->|HTTPS, gzip| API[API NestJS]
  API <--> PG[(PostgreSQL<br/>PostGIS)]
  PG -->|match_jobs| W[MatchWorker<br/>so khớp ở nền]
  W -->|thành tích| PG
```

Database giữ **điểm GPS gốc**. Dải 3D, biểu đồ và pace từng km được tính lại từ điểm gốc mỗi lần mở. Tổng quãng đường và độ cao leo được lưu một lần khi kết thúc buổi, để danh sách và thống kê mở nhanh.

### Lọc GPS

GPS điện thoại luôn có nhiễu. Cộng thẳng các điểm lại thì đứng yên cũng thành đang chạy. App xử lý như sau:

1. Bỏ điểm có sai số trên 25 m.
2. Chưa tính bước ngắn hơn 5 m. Bước chậm hơn 0,5 m/s thì chờ tới khi đã rời chỗ cũ 20 m, vì đứng yên GPS vẫn trôi chậm. App không làm mượt đường để đo, vì cách đó cắt mất cua gắt.
3. Bỏ điểm đòi hỏi tốc độ vô lý so với môn tập. Nếu 5 điểm liên tiếp đều "vô lý" nhưng khớp nhau, thì chính điểm cũ mới sai và app nhận vị trí mới.
4. Độ cao đi qua bộ lọc trung vị, rồi lấy trung bình trong cửa sổ 50 m. Chỉ những đoạn lên từ 3 m trở lên mới tính là leo.
5. Android có thể đổi mốc độ cao giữa buổi, làm số nhảy khoảng 30 m. App nhận ra cú nhảy đó và không tính là leo.

### Vẽ dải 3D

Đường chạy được chia lại thành tối đa 200 vách, chiếu nghiêng lên mặt đĩa, xếp từ xa đến gần rồi vẽ bằng `drawVertices`. Độ sáng của vách tính theo góc với hướng nắng. Phần tính hình tách khỏi phần vẽ nên test được mà không cần màn hình.

### Đồng bộ

App luôn ghi vào SQLite trước. Mỗi thay đổi vào một hàng đợi trong cùng giao dịch, rồi `SyncEngine` gửi lần lượt. Id do app tạo, nên mất phản hồi rồi gửi lại vẫn chỉ có một bản. Máy chủ đánh số mỗi thay đổi, máy khác chỉ hỏi phần mới hơn số đã có.

### So khớp đoạn đường

1. **PostGIS chọn ứng viên.** Lấy các buổi cùng môn đi cách cả hai đầu đoạn không quá 30 m, bằng chỉ mục GiST.
2. **Tìm lúc qua vạch.** Vạch là vòng tròn bán kính 25 m quanh mỗi đầu. Thời điểm qua vạch được nội suy giữa hai điểm GPS. Đứng chờ ở vạch thì tính từ lúc rời vạch đầu tới lúc chạm vạch cuối.
3. **Kiểm tra đường đi.** Ít nhất 95% số mẫu của đoạn phải khớp trong 25 m và đúng thứ tự, tính bằng quy hoạch động. Nhờ vậy chạy ngược chiều hay đi tắt không được tính.
4. **Kiểm tra chiều dài và tốc độ.** Chiều dài lệch không quá 15%, đo trên đường đã làm mượt, vì nhiễu GPS làm đường thô dài ra. Mất tín hiệu quá 30 giây hoặc quá nhanh so với môn tập thì loại.

Tạm dừng vẫn tính giờ. Chạy nhiều vòng thì mỗi vòng là một thành tích. Buổi nhập từ GPX không được xếp hạng vì tệp có thể bị sửa.

App và máy chủ bỏ 200 m quanh nơi bắt đầu và kết thúc trước khi so khớp hay tạo đoạn, để không lộ nhà.

### Đua với kỷ lục

Máy chủ chỉ cho biết kỷ lục nằm ở buổi nào. App tự dựng lại "bóng" của kỷ lục từ đường chạy của chính người đó: ở mỗi mốc 20 m là mấy giây. Lúc đang chạy, từng điểm GPS mới được đặt lên đoạn, tiến độ chỉ tăng không lùi, rồi so giờ với bóng ở cùng chỗ.

Bóng và người đang chạy đi qua **cùng một thuật toán**, nên phần lớn sai lệch triệt tiêu nhau. Trên đường mô phỏng với GPS nhiễu 5 m, 9 trên 10 lần lệch dưới 4,5 giây; nhiễu 12 m thì dưới 12 giây.

Chỉ đua với chính mình, vì đua với người khác thì phải có đường chạy của họ. Lý do đầy đủ ở [ADR 0001](docs/adr/0001-dua-chi-voi-ky-luc-cua-minh.md). Con số lúc đua là tạm tính, thành tích vẫn do máy chủ tính.

### Tốc độ

Đo với 200 người, 5.000 buổi (mỗi buổi 5 km, mỗi giây một điểm) và 40 đoạn:

| Việc | Thường gặp (trung vị) | 95% số lần dưới |
|---|---|---|
| So khớp một buổi với mọi đoạn | 18 ms | 21 ms |
| Mở một đoạn và bảng xếp hạng | 6 ms | 7 ms |
| Tìm đoạn quanh đây | 4 ms | 4 ms |
| Tạo đoạn mới | 14 ms | 16 ms |
| So đoạn mới với các buổi đã có, chạy ở nền | 1,6 giây | 2,0 giây |

Máy đo: Core i7-11800H, RAM 16 GB, Windows 11. Database chạy trong Docker, API chạy cùng máy, từng yêu cầu một. Đây không phải thử tải nhiều người cùng lúc. Chạy lại bằng `npm run seed:demo`.

## Giới hạn

- **Ngưỡng so khớp mới thử trên đường mô phỏng.** Với GPS nhiễu 10 m, có thể bỏ sót tới khoảng 7% lần chạy đúng tuyến, tùy đoạn gốc được ghi sạch đến đâu.
- Đi vòng thêm dưới 15% chiều dài vẫn được tính. Đứng chờ ngay vạch đầu có thể bị cộng cả giờ chờ.
- Người rành kỹ thuật có thể gửi dữ liệu giả lên bảng xếp hạng.
- Vạch của đoạn đường nằm sát nơi bạn xuất phát thì có buổi không được tính, vì máy chủ bỏ 200 m quanh hai đầu. Lúc đua app vẫn báo thời gian tạm tính.
- Bản đồ không xem được khi mất mạng, và OpenGIS.VN không cam kết phục vụ. Lúc đó vẫn thấy đường chạy trên nền trơn.
- Backend mới chạy trên máy cá nhân, chưa đưa lên Internet. Bản phát hành cần `--dart-define=API_URL=https://...`; thiếu thì app chạy như chưa có máy chủ.

- **Vuốt app khỏi danh sách gần đây thì việc ghi dừng.** Mở lại vẫn khôi phục được phần đã ghi. Muốn ghi tiếp cả lúc đó cần viết thêm dịch vụ nền bằng Kotlin.
- **Nếu tắt rồi bật lại vị trí lúc app đang ẩn, phải mở lại app thì mới ghi tiếp.** Android không cho app ẩn tự bắt đầu lại việc ghi vị trí.
- **Chưa thử trên điện thoại thật.** Các ngưỡng lọc là ước lượng. Khi giả lập GPS nhiễu, quãng đường bị tính dư khoảng 1% đến 9% tùy môn. Một số hãng còn tự tắt app chạy nền.
- Chỉ có bản Android.
- Bản APK ký bằng khóa debug, chỉ để cài thử.

## Tiếp theo

Chạy thử ngoài trời để chỉnh ngưỡng, rồi đưa backend lên mạng. Lý do của các lựa chọn nằm ở [tài liệu thiết kế](docs/superpowers/specs/2026-12-27-trien-design.md) và [kế hoạch chặng 2](docs/superpowers/plans/2026-12-28-trien-chang-2.md).

## Nguồn

- Phần tài khoản ở backend và lớp gọi API trong app chép từ QLCT, một dự án khác của cùng tác giả, rồi sửa lại.
- Giao diện tham khảo thiết kế **Ribbon Relief** của [Stringers](https://stringers.io/en/styles/?pick=ribbon-relief). Phần code và nội dung tiếng Việt được viết riêng cho dự án này.
- Bản đồ: © [OpenGIS.VN](https://maps.opengis.vn), dữ liệu © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).
- Font Barlow Condensed, Inter và JetBrains Mono, giấy phép OFL.
