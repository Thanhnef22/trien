# Triền chặng 3: đua, bản đồ, video, demo online

*29/12/2026. Chủ dự án đã duyệt, và chọn viết code trước, đưa lên mạng sau cùng. Từ ngữ theo [CONTEXT.md](../../../CONTEXT.md).*

## 1. Mục tiêu

Làm CV mạnh hơn, chi phí 0 đồng. Người xem chính là nhà tuyển dụng: họ cài APK, thấy ngay bảng xếp hạng có người, và thấy điều các app khác thu phí.

**Đạt khi:**
- Cài APK trên một điện thoại lạ thì đăng ký, đồng bộ và xem bảng xếp hạng được, không cần máy của chủ dự án.
- Tắt mạng vẫn đua được với kỷ lục.
- Không chỗ nào mới làm lộ đường chạy hoặc nơi ở.

**Không làm:** nhóm bạn, đồng hồ, chống gian lận nâng cao, gửi vị trí trực tiếp, kỷ lục 5 km hay mục tiêu tuần, bản đồ offline, dẫn đường, iOS, bảng tin.

## 2. Thứ tự

| Phần | Việc | Vì sao ở vị trí này |
|---|---|---|
| B | Đua | Điểm khác biệt chính |
| C | Bản đồ | Bù thứ cơ bản đang thiếu |
| D | Video dải 3D | Quảng bá; dùng làm ảnh động trong README |
| A | Demo online | Đưa lên một lần, khi đã đủ chức năng |

Mỗi phần dùng được riêng. Dừng ở đâu cũng có bản hoàn chỉnh.

## 3. Phần A: demo online

- API chạy trên Render gói miễn phí, database trên Neon, vùng Singapore. Cấu hình trong `render.yaml`, theo cách Tem đã làm.
- Mã xác minh gửi qua Neon Auth ([ADR 0002](../../adr/0002-neon-auth-chi-xac-minh-email.md)).
- CI trên `main` xanh thì tự nâng cấp database. Việc này không bao giờ xóa dữ liệu; nạp dữ liệu mẫu là một lệnh riêng.
- Dữ liệu mẫu cỡ nhỏ: khoảng 30 người và vài đoạn đường ở Hà Nội, Đà Nẵng và TP.HCM, để tìm quanh đây có kết quả. Tên người hư cấu.
- Giới hạn trước khi mở: mỗi tài khoản có trần số buổi và số lần tải lên, vì Neon miễn phí chỉ có 1 GB. Đo với 5.000 buổi mẫu hết khoảng 305 MB.
- APK đăng ở GitHub Releases, trỏ sẵn tới API này.
- API ngủ thì lần gọi đầu mất khoảng một phút. App phải nói "Máy chủ đang khởi động", không báo lỗi mạng.

**Chủ dự án tự làm:** đăng nhập Neon, tạo Blueprint ở Render, điền các giá trị bí mật.

## 4. Phần B: đua

**App biết đua ở đâu**
- App tải sẵn các đoạn mà người dùng đã có thành tích, kèm kỷ lục, và lưu vào máy. Mất mạng vẫn dùng được.
- Thành tích chỉ có ở buổi được xếp hạng. Người chưa từng bật xếp hạng thì chưa có gì để đua; màn đoạn đường nói rõ điều đó.
- Khách không đua, vì đoạn đường nằm trên máy chủ.
- Buổi đang ghi không cần bật xếp hạng vẫn đua được. Kết quả đua không tự gửi đi đâu.

**Lúc chạy**
- Vào đoạn khi qua vạch đầu đúng chiều, trong 25 m như máy chủ. Mỗi lúc chỉ đua một đoạn; hai đoạn chồng nhau thì theo đoạn bắt đầu trước.
- Tiến độ là chỗ gần nhất trên đoạn, chỉ tiến không lùi. Chênh lệch bằng thời gian đã chạy trừ thời gian của kỷ lục ở cùng chỗ đó.
- Lệch khỏi đoạn quá 25 m trong 10 giây thì thôi đua và báo một lần.
- Tạm dừng vẫn tính giờ, như bảng xếp hạng.
- Về đích hiện "tạm tính". Số chính thức do máy chủ tính, có thể lệch vài giây.

**Giọng nói**
- Đọc lúc vào đoạn, giữa đoạn và về đích; ngoài đoạn thì đọc pace mỗi km. Tắt được riêng từng loại trong Cài đặt.
- Dùng giọng tiếng Việt có sẵn của Android. Máy không có thì app nói rõ và chỉ hiện chữ.
- Nhạc đang phát chỉ nhỏ đi, không dừng.

## 5. Phần C: bản đồ

- Dùng `flutter_map` và ảnh bản đồ OpenGIS.VN như Tem: bản sáng, bản tối, dòng ghi nguồn. Thêm nút đổi sang bản địa hình có đường đồng mức.
- Có ở màn chi tiết buổi tập, màn đoạn đường và tab tìm đoạn. Dải 3D vẫn là hình chính.
- **Mặc định tắt.** Lần đầu bấm "Xem bản đồ", app nói rõ máy chủ OpenGIS.VN sẽ biết khu vực đang xem. Tắt lại được trong Cài đặt. Khách chưa bật thì app vẫn không gọi mạng lần nào.
- Bản đồ buổi tập chỉ chủ buổi thấy, nên vẽ cả đường. Màn đoạn đường chỉ vẽ đoạn đường.
- Mất mạng hoặc bị giới hạn lượt tải thì vẫn thấy đường đi trên nền trơn.
- Giới hạn của nguồn: không cam kết phục vụ, không công bố số lượt, cấm tải hàng loạt.

## 6. Phần D: video

- Video dọc 720 × 1280, khoảng 8 giây: dải 3D xoay một vòng, kèm quãng đường, thời gian, độ cao leo, tên môn và chữ Triền.
- Không có bản đồ, tên buổi hay ngày giờ. Cắt vùng giữ kín ở hai đầu; buổi quá ngắn, không còn gì sau khi cắt, thì không tạo được và nói rõ.
- Dựng từng khung bằng chính phần vẽ dải 3D, nén bằng bộ mã hóa có sẵn của Android. Không thêm thư viện FFmpeg vì quá nặng.
- Chia sẻ qua bảng chia sẻ của Android. App không tự đăng.

## 7. Rủi ro

| Rủi ro | Cách xử lý |
|---|---|
| Ngưỡng GPS mới thử trên dữ liệu mô phỏng | Chạy thử ngoài trời trước khi xong phần B |
| Nén video bằng Android chưa từng thử trong dự án | Làm bản thử ngay đầu phần D; không đạt thì hỏi lại chủ dự án |
| Neon Auth giới hạn lượt gửi mã theo máy chủ | Chấp nhận cho demo, README nêu rõ |
| OpenGIS.VN ngừng hoặc giới hạn | Địa chỉ nằm ở một chỗ trong app, đổi nguồn được |
| Người lạ tải đường chạy thật lên bản demo | Màn đăng ký nói đây là bản thử và có thể bị xóa dữ liệu |

## 8. Kiểm tra

- **A:** cài APK trên máy không cùng mạng, đi từ đăng ký đến bảng xếp hạng.
- **B:** phần tính là hàm thuần, test bằng các buổi mô phỏng đã có, so chênh lệch lúc về đích với kết quả của máy chủ. Thử trên máy ảo với mạng tắt.
- **C:** test rằng chưa bật thì không có lượt gọi mạng nào.
- **D:** test rằng khung hình không chứa điểm nào trong vùng giữ kín; mở video trên máy ảo.
