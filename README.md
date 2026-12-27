# Triền

App Android ghi buổi chạy, đạp xe và leo núi bằng GPS, rồi dựng đường đi thành **dải địa hình 3D**. Dữ liệu nằm trên máy, không cần tài khoản.

Viết bằng Flutter. Phần 3D tự vẽ bằng `CustomPainter`, không dùng thư viện đồ họa.

| Hôm nay | Đang ghi | Chi tiết | Tháng |
|---|---|---|---|
| ![Hôm nay](docs/images/today.png) | ![Đang ghi](docs/images/recording.png) | ![Chi tiết](docs/images/detail.png) | ![Tháng](docs/images/month.png) |

| Nhật ký | Dữ liệu | Hôm nay, chế độ tối | Chi tiết, chế độ tối |
|---|---|---|---|
| ![Nhật ký](docs/images/logbook.png) | ![Dữ liệu](docs/images/data.png) | ![Hôm nay tối](docs/images/today-dark.png) | ![Chi tiết tối](docs/images/detail-dark.png) |

## Tính năng

- Ghi buổi tập cả khi tắt màn hình hoặc chuyển sang app khác. Có tạm dừng, tiếp tục.
- Mỗi điểm GPS được lưu ngay. App bị tắt giữa chừng thì mở lại có thể ghi tiếp.
- Dải 3D xoay được, biểu đồ độ cao, pace từng km.
- Thống kê tuần và tháng, mỗi ngày là một cột 3D.
- Nhập và xuất GPX. Nhập trùng thì báo.
- Giao diện sáng và tối, dùng được với trình đọc màn hình và chữ phóng to.

## Chạy thử

Cần Flutter 3.47.4 và Android SDK 37.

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
flutter test integration_test
```

Lệnh cuối cần máy ảo hoặc điện thoại đang kết nối. Ảnh chuẩn của dải 3D chỉ so trên Windows, vì mỗi hệ điều hành vẽ chữ hơi khác.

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
```

Database giữ **điểm GPS gốc**. Dải 3D, biểu đồ và pace từng km được tính lại từ điểm gốc mỗi lần mở. Tổng quãng đường và độ cao leo được lưu một lần khi kết thúc buổi, để danh sách và thống kê mở nhanh.

### Lọc GPS

GPS điện thoại luôn có nhiễu. Cộng thẳng các điểm lại thì đứng yên cũng thành đang chạy. App xử lý như sau:

1. Bỏ điểm có sai số trên 25 m.
2. Bỏ bước đi ngắn hơn 3 m, vì đó thường là rung khi đứng yên.
3. Bỏ điểm đòi hỏi tốc độ vô lý so với môn tập. Nếu 5 điểm liên tiếp đều "vô lý" nhưng khớp nhau, thì chính điểm cũ mới sai và app nhận vị trí mới.
4. Độ cao đi qua bộ lọc trung vị, rồi lấy trung bình trong cửa sổ 50 m. Chỉ những đoạn lên từ 3 m trở lên mới tính là leo.
5. Android có thể đổi mốc độ cao giữa buổi, làm số nhảy khoảng 30 m. App nhận ra cú nhảy đó và không tính là leo.

### Vẽ dải 3D

Đường chạy được chia lại thành tối đa 200 vách, chiếu nghiêng lên mặt đĩa, xếp từ xa đến gần rồi vẽ bằng `drawVertices`. Độ sáng của vách tính theo góc với hướng nắng. Phần tính hình tách khỏi phần vẽ nên test được mà không cần màn hình.

## Giới hạn

- **Vuốt app khỏi danh sách gần đây thì việc ghi dừng.** Mở lại vẫn khôi phục được phần đã ghi. Muốn ghi tiếp cả lúc đó cần viết thêm dịch vụ nền bằng Kotlin.
- **Nếu tắt rồi bật lại vị trí lúc app đang ẩn, phải mở lại app thì mới ghi tiếp.** Android không cho app ẩn tự bắt đầu lại việc ghi vị trí.
- **Chưa thử trên điện thoại thật.** Các ngưỡng lọc là ước lượng. Khi giả lập GPS nhiễu, quãng đường bị tính dư khoảng 1% đến 9% tùy môn. Một số hãng còn tự tắt app chạy nền.
- Chỉ có bản Android.
- Bản APK ký bằng khóa debug, chỉ để cài thử.

## Tiếp theo

Chặng 2 thêm backend NestJS và PostGIS: người dùng tạo đoạn đường, ai chạy qua cũng được tự tính giờ và xếp hạng. Chi tiết ở [tài liệu thiết kế](docs/superpowers/specs/2026-12-27-trien-design.md).

## Nguồn

- Giao diện tham khảo thiết kế **Ribbon Relief** của [Stringers](https://stringers.io/en/styles/?pick=ribbon-relief). Phần code và nội dung tiếng Việt được viết riêng cho dự án này.
- Font Barlow Condensed, Inter và JetBrains Mono, giấy phép OFL.
