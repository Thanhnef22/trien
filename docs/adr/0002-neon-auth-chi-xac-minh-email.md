---
status: accepted
---

# Bản demo dùng Neon Auth chỉ để xác minh email

Render gói miễn phí chặn các cổng gửi thư, nên bản demo không tự gửi mã được. Chúng tôi để Neon Auth gửi và kiểm tra mã 6 số, còn tài khoản, mật khẩu và phiên vẫn là của Triền. Chạy trên máy thì vẫn gửi qua SMTP như cũ. Cách này đã dùng ở Tem.

## Các cách đã xem xét

- **Chuyển hẳn sang Neon Auth:** bớt code, nhưng bỏ đi phần tài khoản đã viết và test kỹ, và không chạy được trên máy nếu thiếu Neon.
- **Chỉ cho dùng tài khoản mẫu:** không cần gửi thư, nhưng người xem không tự đăng ký được.

## Hệ quả

Neon giới hạn lượt gửi theo địa chỉ máy chủ, và mọi người dùng chung địa chỉ đó. Đủ cho bản demo, không đủ cho người dùng thật.
