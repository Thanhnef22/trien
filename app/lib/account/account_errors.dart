import 'account_controller.dart';
import 'api_client.dart';

String accountError(Object error) => switch (error) {
  RecordingInProgress() => 'Hãy kết thúc buổi đang ghi rồi thử lại.',
  OtherAccount() =>
    'Máy này đang giữ buổi tập của tài khoản khác. Hãy đăng xuất tài khoản '
        'đó trước.',
  NetworkFailure() => 'Không có mạng. Bạn thử lại nhé.',
  SessionExpired() => 'Phiên đăng nhập đã hết. Hãy đăng nhập lại.',
  ApiException(code: 'invalid_credentials') =>
    'Email hoặc mật khẩu không đúng.',
  ApiException(code: 'invalid_code') =>
    'Mã không đúng hoặc đã hết hạn. Hãy thử lại hoặc xin mã mới.',
  ApiException(code: 'wrong_password') => 'Mật khẩu không đúng.',
  ApiException(code: 'validation_failed') =>
    'Thông tin chưa hợp lệ. Hãy kiểm tra lại.',
  ApiException(code: 'too_many_requests') =>
    'Bạn đã thử quá nhiều lần. Hãy đợi 15 phút.',
  ApiException(code: 'segment_out_of_range') =>
    'Khoảng này đi qua chỗ tạm dừng hoặc vùng giữ kín.',
  ApiException(code: 'segment_length_invalid') =>
    'Đoạn phải dài từ 300 m đến 20 km.',
  ApiException(code: 'segment_in_use') =>
    'Đã có người khác trên bảng nên không xóa được.',
  ApiException(code: 'not_found') =>
    'Không tìm thấy. Có thể đã bị xóa từ máy khác.',
  ApiException(status: >= 500) =>
    'Máy chủ đang gặp sự cố. Bạn thử lại sau nhé.',
  _ => 'Chưa làm được. Bạn thử lại nhé.',
};
