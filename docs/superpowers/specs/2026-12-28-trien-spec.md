# Triền: app chạy bộ GPS có xếp hạng theo đoạn đường

*Bản nháp, chưa đăng lên issue tracker. Nhãn dự kiến: `ready-for-agent`.*

## Problem Statement

Người tập chạy, đạp xe hoặc leo núi muốn ghi lại buổi tập bằng điện thoại và xem lại thật rõ: đã đi bao xa, leo bao nhiêu, nhanh hay chậm ở đoạn nào. Các app phổ biến thì hoặc thu phí, hoặc bắt buộc tài khoản, hoặc hiển thị số liệu khô khan. Người tập cũng muốn so mình với người khác trên cùng một đoạn đường quen thuộc, nhưng không muốn đường chạy riêng của mình bị lộ, và không muốn đường của mình bị tính gian.

Với người phát triển, dự án này là bằng chứng về khả năng ghi GPS nền, xử lý dữ liệu nhiễu, tự vẽ đồ họa và thiết kế backend có truy vấn địa lý.

## Solution

Một app Android tên Triền:

- Ghi buổi chạy, đạp xe, leo núi. Tắt màn hình vẫn ghi; app bị tắt giữa chừng thì khôi phục được buổi đang dở.
- Xem lại từng buổi bằng một dải địa hình 3D tự vẽ, cùng số liệu và biểu đồ độ cao.
- Xem thống kê theo ngày, tuần và tháng.
- Nhập và xuất file GPX.
- Dùng đầy đủ khi chưa có tài khoản. Khi muốn, đăng ký để sao lưu và đồng bộ buổi tập.
- Tạo đoạn đường từ một buổi tập, và xem bảng xếp hạng những lần chạy trên đoạn đó. Chỉ buổi người dùng bật xếp hạng mới được tính; đoạn đầu và cuối nhà riêng được che.

Giao diện tiếng Việt, có chế độ sáng và tối, theo phong cách Ribbon Relief nhưng đổi tên, nội dung và phông chữ.

## User Stories

### Ghi buổi tập

1. As a người chạy, I want bắt đầu một buổi chạy chỉ bằng một nút, so that tôi không mất thời gian thiết lập trước khi ra đường.
2. As a người đạp xe, I want chọn môn đạp xe trước khi bắt đầu, so that số liệu và ngưỡng lọc đúng với môn của tôi.
3. As a người leo núi, I want chọn môn leo núi, so that tốc độ tối đa cho phép phù hợp với tôi khi đi bộ dốc.
4. As a người tập, I want thấy quãng đường, thời gian, pace và trạng thái GPS ngay trên màn hình ghi, so that tôi biết buổi tập đang diễn ra thế nào.
5. As a người tập, I want buổi tập tiếp tục ghi khi tôi tắt màn hình, so that tôi không phải giữ điện thoại sáng suốt buổi.
6. As a người tập, I want thấy thông báo thường trực khi đang ghi, so that tôi biết app vẫn đang chạy và chạm vào để mở lại.
7. As a người tập, I want tạm dừng khi nghỉ ở quán nước, so that thời gian nghỉ không làm pace của tôi xấu đi.
8. As a người tập, I want tiếp tục sau khi tạm dừng, so that buổi tập được nối lại đúng chỗ.
9. As a người tập, I want quãng đường khi nghỉ không bị cộng thêm, so that khoảng cách hiển thị đúng với thực tế đã đi.
10. As a người tập, I want giữ nút kết thúc một giây thay vì bấm nhanh, so that tôi không vô tình kết thúc buổi tập.
11. As a người tập, I want app bị hệ điều hành tắt giữa buổi tập thì không mất những điểm đã ghi, so that tôi không phải chạy lại.
12. As a người tập, I want mở app lại và được hỏi có tiếp tục, kết thúc và lưu, hay xóa buổi đang dở, so that tôi quyết định được số phận buổi đó.
13. As a người tập, I want khoảng thời gian app bị tắt được tính là nghỉ, so that pace không bị tính sai khi tôi tắt app giữa đường.
14. As a người tập, I want thấy "Đang tìm GPS" khi mất tín hiệu quá 10 giây, so that tôi biết vì sao số liệu đứng yên.
15. As a người tập, I want đồng hồ vẫn chạy khi mất GPS, so that tổng thời gian của buổi không bị thiếu.
16. As a người tập, I want GPS có lại thì buổi tập ghi tiếp, so that một đoạn mất tín hiệu không làm hỏng cả buổi.
17. As a người tập, I want được cảnh báo khi kết thúc một buổi dưới 100 m hoặc dưới 1 phút, so that tôi chọn có lưu hay không.
18. As a người dùng, I want bị từ chối quyền vị trí thì app giải thích và đưa tôi tới cài đặt, so that tôi biết cần làm gì.
19. As a người dùng, I want app không đòi quyền vị trí "luôn luôn", so that tôi yên tâm cấp quyền.
20. As a người dùng, I want không ghi khi chỉ được cấp vị trí gần đúng, so that số liệu không sai hàng trăm mét mà tôi không biết.
21. As a người dùng, I want chỉ một buổi tập được mở cùng lúc, so that tôi không vô tình có hai buổi chồng nhau.

### Lọc và số liệu

22. As a người tập, I want điểm GPS có sai số lớn bị bỏ, so that quãng đường không bị cộng thêm những bước nhảy vô lý.
23. As a người tập, I want điểm GPS nhảy xa bất thường bị bỏ, so that một điểm lỗi không làm tôi trông như chạy với tốc độ xe máy.
24. As a người tập, I want khi đứng yên ở đèn đỏ quãng đường không tăng vì GPS rung, so that số liệu không bị thổi phồng.
25. As a người tập, I want tổng độ cao leo không bị tăng do đường bằng có độ cao nhiễu, so that con số leo phản ánh địa hình thật.
26. As a người tập, I want pace tính theo thời gian không nghỉ, so that pace phản ánh sức tôi.
27. As a người tập, I want xem pace từng km, so that tôi thấy mình giữ nhịp thế nào.
28. As a người tập, I want số liệu của một buổi không đổi khi tôi mở lại, so that tôi tin vào app.
29. As a người phát triển, I want đổi ngưỡng lọc rồi tính lại được số liệu từ điểm gốc, so that tôi chỉnh được app sau khi thử ngoài trời.

### Xem lại và thống kê

30. As a người tập, I want xem dải địa hình 3D của buổi gần nhất ở màn hình Hôm nay, so that tôi thấy hình dạng buổi tập ngay khi mở app.
31. As a người tập, I want xoay dải 3D bằng tay, so that tôi nhìn được địa hình từ nhiều góc.
32. As a người tập, I want dải 3D không bị phóng đại khi đường bằng, so that một đoạn phẳng không trông như núi.
33. As a người tập, I want dải 3D vẫn hiện khi buổi tập không có độ cao, so that tôi vẫn xem được buổi đó.
34. As a người tập, I want thấy tổng quãng đường trong tuần ở Hôm nay, so that tôi biết tiến độ của mình.
35. As a người tập, I want Nhật ký hiện dải 7 ngày và danh sách buổi tập, so that tôi xem nhanh các buổi gần đây.
36. As a người tập, I want mỗi buổi trong danh sách có một dải nhỏ, so that tôi nhận ra buổi nào đáng nhớ.
37. As a người tập, I want Chi tiết hiện bốn số liệu chính, biểu đồ độ cao và pace từng km, so that tôi thấy đủ thông tin về buổi đó.
38. As a người tập, I want đổi tên buổi tập, so that "Chạy buổi sáng" trở nên có ý nghĩa với tôi.
39. As a người tập, I want tên mặc định theo buổi trong ngày, so that danh sách dễ đọc ngay từ đầu.
40. As a người tập, I want xem tháng bằng lưới cột 3D theo ngày, so that tôi nhìn thấy những ngày tập dày và những ngày nghỉ.
41. As a người tập, I want xem tổng tháng và tỉ lệ từng môn, so that tôi biết mình tập môn nào nhiều nhất.
42. As a người tập, I want chuyển buổi tập về đúng ngày địa phương, so that buổi chạy lúc nửa đêm vẫn vào đúng ngày.
43. As a người dùng có tiếng khiếm thị, I want các phần tử đồ họa có nhãn cho trình đọc màn hình, so that tôi nghe được số liệu chính.
44. As a người dùng, I want app giảm chuyển động khi tôi bật tùy chọn giảm chuyển động của máy, so that tôi không bị khó chịu.
45. As a người dùng, I want chữ phóng to đến 1,3 lần vẫn đọc được, so that màn hình không bị cắt.

### Nhập, xuất và sao lưu trên máy

46. As a người dùng, I want nhập file GPX 1.0 hoặc 1.1, so that tôi xem được buổi tập từ đồng hồ hoặc app khác.
47. As a người dùng, I want nhập một file lớn đến 20 MB, so that buổi dài không bị từ chối.
48. As a người dùng, I want file GPX hỏng được báo lỗi rõ ràng và không ghi dở dữ liệu, so that dữ liệu của tôi không bị hỏng.
49. As a người dùng, I want file GPX thiếu thời gian bị từ chối kèm lý do, so that tôi biết vì sao không nhập được.
50. As a người dùng, I want file GPX thiếu độ cao vẫn nhập được, so that tôi xem được quãng đường.
51. As a người dùng, I want nhập lại đúng buổi đã có thì app báo trùng, so that tôi không có hai bản của cùng một buổi.
52. As a người dùng, I want xuất buổi tập ra GPX qua hộp thoại chia sẻ, so that tôi gửi được cho app khác.
53. As a người dùng, I want xóa một buổi tập, so that tôi bỏ được buổi không mong muốn.
54. As a người dùng, I want chuyển chế độ sáng và tối, so that app dễ nhìn ở mọi điều kiện ánh sáng.

### Tài khoản và đồng bộ

55. As a người dùng, I want dùng app đầy đủ mà không cần tài khoản, so that tôi không phải đăng ký chỉ để ghi một buổi chạy.
56. As a người dùng, I want đăng ký bằng email và xác minh, so that tài khoản của tôi được bảo vệ.
57. As a người dùng, I want đặt lại mật khẩu qua email, so that tôi lấy lại được tài khoản khi quên.
58. As a người dùng, I want đăng nhập trên máy mới và thấy buổi tập của mình, so that dữ liệu không gắn chặt với một điện thoại.
59. As a người dùng, I want buổi tập đã ghi trước khi đăng nhập được hỏi có chuyển vào tài khoản không, so that tôi không mất dữ liệu đã ghi.
60. As a người dùng, I want không đăng nhập hoặc đăng xuất khi đang ghi, so that buổi tập không bị ảnh hưởng.
61. As a người dùng, I want được cảnh báo khi đăng xuất mà còn buổi chưa tải lên, so that tôi không mất buổi đó.
62. As a người dùng, I want buổi tập tự tải lên khi có mạng sau khi kết thúc, so that tôi không phải làm gì thêm.
63. As a người dùng, I want các buổi trên hai máy cùng hiện đúng sau khi đồng bộ, so that tôi tin được dữ liệu ở đâu cũng giống nhau.
64. As a người dùng, I want xóa tài khoản và toàn bộ buổi tập của tôi, so that tôi có quyền rút khỏi dịch vụ.
65. As a người dùng, I want được nói rõ rằng đoạn đường tôi đã tạo vẫn còn nhưng không còn tên tôi khi xóa tài khoản, so that tôi hiểu trước khi bấm.

### Đoạn đường và xếp hạng

66. As a người chạy, I want chọn một khoảng trên biểu đồ độ cao để tạo đoạn đường, so that tôi chỉ lấy đúng phần tôi muốn so.
67. As a người chạy, I want đặt tên cho đoạn đường, so that người khác nhận ra đoạn đó.
68. As a người chạy, I want đoạn đường có chiều đi, so that chạy ngược chiều không được tính.
69. As a người chạy, I want đoạn chỉ nằm trong một chặng liên tục, so that đoạn không bị ghép qua chỗ tạm dừng.
70. As a người chạy, I want đoạn từ 300 m đến 20 km, so that đoạn quá ngắn hoặc quá dài không gây nhiễu bảng xếp hạng.
71. As a người chạy, I want thấy vùng nhà riêng bị tô mờ khi tạo đoạn, so that tôi biết điểm nào không được chia sẻ.
72. As a người chạy, I want xếp hạng tắt mặc định, so that buổi tập của tôi không lên bảng nếu tôi không muốn.
73. As a người chạy, I want bật xếp hạng cho từng buổi, so that tôi chọn buổi nào được tính.
74. As a người chạy, I want tắt xếp hạng hoặc xóa buổi thì thành tích biến mất ngay, so that bảng không còn kết quả của buổi đã rút lại.
75. As a người chạy, I want buổi tập của tôi được so khớp với đoạn khi tôi đi đúng tuyến, so that thành tích của tôi được tự động tính.
76. As a người chạy, I want buổi đi lạc khỏi đoạn không được tính, so that bảng không có kết quả sai.
77. As a người chạy, I want đường vòng quá dài so với đoạn không được tính, so that không ai lợi bằng cách đi vòng.
78. As a người chạy, I want giờ qua hai đầu đoạn được nội suy từ điểm GPS, so that thời gian không phụ thuộc vào việc điểm GPS trùng đúng vạch.
79. As a người chạy, I want thời gian xếp hạng tính cả lúc tạm dừng, so that không ai nghỉ giữa đoạn mà vẫn có kết quả đẹp.
80. As a người chạy, I want buổi có mất tín hiệu quá 30 giây khi không tạm dừng bị loại, so that không ai khai thời gian bằng cách tắt GPS.
81. As a người chạy, I want thấy "Đang tính thành tích" sau khi tải lên, so that tôi biết kết quả chưa có ngay.
82. As a người chạy, I want chạy nhiều lần trên một đoạn và thấy từng lần, so that tôi theo dõi tiến bộ.
83. As a người chạy, I want bảng xếp hạng chỉ hiện lần tốt nhất của mỗi người, so that bảng không bị lặp.
84. As a người chạy, I want hòa thì người đạt trước đứng trên, so that kết quả có thứ tự rõ ràng.
85. As a người chạy, I want xem 50 người đầu và vị trí của mình, so that tôi thấy mình đứng ở đâu.
86. As a người chạy, I want xem các đoạn gần tôi trong khoảng 10 km, so that tôi tìm được đoạn để chạy.
87. As a người chạy, I want xóa đoạn tôi đã tạo khi chưa có ai khác trên bảng, so that tôi sửa được lỗi của mình.
88. As a người chạy, I want đường đi của tôi không hiện cho người khác, so that tuyến tập riêng của tôi không bị lộ.
89. As a người chạy, I want người khác chỉ thấy tên hiển thị, thành tích và ngày, so that họ không thấy giờ tôi ra đường hay email.
90. As a người dùng, I want tên hiển thị không bắt buộc là tên thật, so that tôi giữ được sự riêng tư khi tham gia bảng.
91. As a người dùng, I want không thể lấy đường đi của người khác qua API, so that quyền riêng tư được bảo đảm ở máy chủ.
92. As a người dùng, I want buổi riêng tư của tôi trả về "không tìm thấy" với người khác, so that người lạ không dò được là buổi đó có tồn tại.
93. As a người dùng, I want vị trí tìm đoạn gần tôi được làm tròn trước khi gửi, so that máy chủ không biết chính xác nhà tôi.

### Chất lượng và độ tin cậy

94. As a người dùng, I want buổi đã tải lên tải lại không tạo bản trùng, so that mạng chập chờn không làm đôi dữ liệu.
95. As a người dùng, I want dải 3D xoay mượt, so that thao tác không bị giật.
96. As a người dùng, I want mọi màn hình có trạng thái trống, đang tải và lỗi, so that tôi luôn biết app đang làm gì.
97. As a người dùng, I want app vẫn dùng được khi không có mạng, so that ghi buổi tập không phụ thuộc vào kết nối.
98. As a người dùng, I want buổi tập đang tải lên không bị mất khi app tắt, so that dữ liệu được gửi đủ.
99. As a quản trị, I want máy chủ không ghi vị trí chính xác vào nhật ký, so that dữ liệu đường đi không bị lộ qua log.
100. As a người dùng, I want máy chủ tự tính lại quãng đường và kiểm tra tọa độ, so that app không gửi số liệu sai mà không bị phát hiện.

## Implementation Decisions

**Phạm vi và chia chặng**
- Chặng 1 là app chạy trên máy, không cần mạng, không cần tài khoản.
- Chặng 2 thêm backend, tài khoản, đồng bộ, đoạn đường và xếp hạng.
- Mỗi chặng có kế hoạch triển khai riêng; chặng 1 có bản demo được.

**Ghi buổi tập**
- Trạng thái buổi: đang ghi, tạm dừng, đã kết thúc. Mỗi lúc chỉ một buổi chưa kết thúc.
- Mỗi lần tiếp tục mở một chặng mới. Quãng đường không cộng nối giữa hai chặng.
- Mỗi điểm GPS được ghi vào bộ nhớ máy trước khi cập nhật màn hình.
- Lấy GPS bằng dịch vụ nền có thông báo thường trực; không yêu cầu quyền vị trí luôn luôn.
- Độ cao dùng mực nước biển nếu thiết bị hỗ trợ; nếu không thì dùng độ cao ellipsoid và ghi chú sai khác.

**Bộ lọc và số liệu** *(ngưỡng là giá trị ban đầu, cần chỉnh sau khi thử ngoài trời)*
- Bỏ điểm có sai số trên 25 m, điểm không mới hơn điểm trước, và điểm nhảy với tốc độ suy ra vượt ngưỡng theo môn: 12 m/s chạy, 30 m/s đạp xe, 6 m/s leo núi.
- Chỉ cộng quãng đường khi đã đi ít nhất 5 m từ điểm tính gần nhất; đi chậm hơn 0,5 m/s thì phải rời xa 20 m.
- Độ cao: trung vị 5 điểm, rồi trung bình trong 50 m đường đi. Tổng leo chỉ cộng khi thay đổi từ 3 m trở lên.
- Bộ lọc là hàm thuần, không gọi GPS hay cơ sở dữ liệu, để test được với dữ liệu tổng hợp.
- Điểm gốc (kể cả điểm bị bỏ, kèm sai số) được lưu để tính lại khi đổi ngưỡng.
- `moving` là tổng thời gian các chặng, dùng cho pace. `elapsed` là từ bắt đầu đến kết thúc, dùng cho xếp hạng.

**Dữ liệu trên máy**
- Hai bảng chính: buổi tập (số liệu tổng được tính khi kết thúc và lưu lại) và điểm gốc. Thêm bảng chặng để ghi giờ đúng cả khi GPS chưa có tín hiệu.
- Ràng buộc trong cơ sở dữ liệu bảo đảm chỉ một buổi đang mở, không chỉ dựa vào mã app.
- Xóa buổi xóa luôn điểm và chặng qua khóa ngoại có xóa theo.
- Mỗi tài khoản có một tệp cơ sở dữ liệu riêng; có thêm một tệp cho khách.
- Buổi tập thuộc ngày địa phương lúc bắt đầu.

**GPX**
- Đọc GPX 1.0 và 1.1; mỗi `trkseg` là một chặng. Tối đa 20 MB.
- Thiếu độ cao: dải phẳng. Thiếu thời gian: từ chối với lý do cụ thể.
- Phân biệt các lỗi: tệp quá lớn, tệp hỏng, không có đường đi, thiếu thời gian.
- Nhập là một giao dịch: lỗi giữa chừng không để lại dữ liệu dở.
- Buổi trùng được nhận diện bằng giờ bắt đầu và thời điểm của điểm đầu và điểm cuối.
- Xuất GPX 1.1 qua hộp thoại chia sẻ hệ điều hành.

**Dải địa hình 3D**
- Các hàm tính hình (đổi tọa độ, rút điểm, chiếu, sắp thứ tự, màu, ánh sáng) là hàm thuần, tách khỏi việc vẽ.
- Rút còn tối đa 200 đoạn. Chiếu nghiêng hệ số 0,42, vẽ từ xa đến gần.
- Biên độ độ cao tối thiểu 30 m.
- Các chặng vẽ rời, không nối bằng vách giả.
- Hình chỉ tính lại khi dữ liệu hoặc góc xoay đổi.
- Mục tiêu 60 khung hình mỗi giây khi xoay.
- Có nhãn ngữ nghĩa cho trình đọc màn hình; tôn trọng tùy chọn giảm chuyển động.

**Giao diện**
- Theo hệ thống thiết kế Ribbon Relief, đổi tên, nội dung, biểu tượng và phông chữ (Barlow Condensed, Inter, JetBrains Mono; giấy phép OFL, có tiếng Việt).
- Năm màn hình chính: Hôm nay, Đang ghi, Nhật ký, Chi tiết, Tháng. Tab thứ tư là Dữ liệu (chặng 1) và Đoạn đường (chặng 2).
- Phần Dữ liệu chuyển vào nút Cài đặt trên Hôm nay ở chặng 2.

**Tài khoản và đồng bộ (chặng 2)**
- Tài khoản tùy chọn. Đăng ký có xác minh email; đặt lại mật khẩu qua email; xóa tài khoản xóa buổi tập và thành tích.
- Chỉ buổi đã kết thúc được tải lên. Đường đi không sửa sau khi kết thúc; chỉ tên và cờ xếp hạng sửa được.
- Hai máy cùng sửa một buổi: lần đến máy chủ sau thắng.
- Đồng bộ theo số revision tăng dần. Đường đi tải riêng khi mở buổi tập, rồi lưu trên máy.
- Không đăng nhập hoặc đăng xuất khi đang ghi.

**Đoạn đường và xếp hạng (chặng 2)**
- Đoạn dài 300 m đến 20 km, có chiều, gắn với một môn, nằm trong một chặng liên tục.
- Người tạo chỉ xóa đoạn khi chưa có ai khác trên bảng.
- Xếp hạng tắt mặc định; bật cho từng buổi.
- Bỏ mọi điểm trong bán kính 200 m quanh điểm đầu và điểm cuối buổi trước khi so khớp hoặc tạo đoạn. Đường bị tách tại vùng này, không so khớp xuyên qua.
- Khớp đoạn theo hai bước: PostGIS lọc ứng viên bằng chỉ mục không gian; hàm TypeScript kiểm tra chi tiết.
- Kiểm tra chi tiết: lấy mẫu mỗi 20 m; ít nhất 95% mẫu có đường trong 25 m và đúng thứ tự; độ dài phần chạy lệch không quá 15%; giờ qua hai đầu nội suy giữa hai điểm.
- Loại lần có mất tín hiệu quá 30 giây khi không tạm dừng, hoặc tốc độ trung bình vượt 7 m/s chạy, 20 m/s đạp xe, 4 m/s leo núi.
- Thành tích dùng `elapsed`. Bảng lấy lần tốt nhất của mỗi người; hòa thì người đạt trước đứng trên. Bảng trả 50 người đầu cùng vị trí người xem.
- Buổi nhập từ GPX không được xếp hạng.
- Xử lý nền: việc so khớp nằm trong bảng việc (`match_jobs`) được thêm trong cùng giao dịch với thay đổi gây ra nó. Người xử lý lấy việc bằng khóa hàng có bỏ qua hàng đã khóa; lỗi thử lại tối đa 5 lần với khoảng cách tăng dần, rồi ghi lỗi.
- Làm lại một việc thay thế kết quả cũ trong một giao dịch, không cộng dồn. Trước khi ghi, kiểm tra buổi còn tồn tại và còn bật xếp hạng.
- Không dùng Redis.

**Máy chủ (chặng 2)**
- Stack: Node.js 22, NestJS 12, Prisma 7, PostgreSQL 17 với PostGIS, Docker Compose.
- Kiểu hình học không được Prisma hỗ trợ: khai báo là kiểu không hỗ trợ và truy vấn bằng SQL có tham số.
- Các phần tài khoản, định dạng lỗi, giới hạn tần suất, xác minh email được mang từ QLCT và chỉnh lại; README ghi nguồn.
- Mọi đường dẫn đều cần đăng nhập. Truy cập buổi của người khác trả 404.
- Giới hạn mỗi buổi: 50.000 điểm và 10 MB sau giải nén. Máy chủ kiểm tra tọa độ, thứ tự thời gian và tự tính lại quãng đường.
- Vị trí tìm đoạn gần được làm tròn khoảng 1 km ở app; máy chủ không ghi vị trí chính xác vào nhật ký.
- Đường dẫn chính: tạo, sửa, xóa buổi; lấy đường đi và thành tích của buổi; đồng bộ theo mốc; tạo, tìm, xem và xóa đoạn.
- Tạo đoạn nhận một buổi và khoảng đã chọn.

**Giới hạn đã biết, phải nêu trong README**
- Người rành kỹ thuật có thể giả API và gửi dữ liệu giả. Xếp hạng chỉ chống gian lận thông thường.
- Các ngưỡng lọc và so khớp là giá trị ban đầu.

## Testing Decisions

**Nguyên tắc:** test hành vi bên ngoài, không test chi tiết cài đặt. Test dùng dữ liệu tổng hợp hoặc GPS giả, không cần thiết bị thật để chạy trong CI.

**Chặng 1**
- Hàm thuần (bộ lọc, số liệu, đọc và ghi GPX, phép chiếu và sắp thứ tự của dải 3D): test trực tiếp với dữ liệu tổng hợp, kể cả đường bằng, đường nhảy điểm, đường có mất tín hiệu, đường không có độ cao.
- Lưu trữ: test với cơ sở dữ liệu trong bộ nhớ. Kiểm tra khôi phục buổi dang dở, tạm dừng và tiếp tục, xóa, nhập trùng, nhập lỗi giữa chừng.
- Điều khiển ghi: test với nguồn GPS giả và đồng hồ giả. Kiểm tra điểm được lưu trước khi màn hình cập nhật, tắt GPS rồi bật lại, không đăng ký lại làm mất dịch vụ nền, lỗi ghi database.
- Giao diện: test từng màn hình với dữ liệu, trống, đang tải, lỗi; so ảnh cho dải 3D ở vài góc xoay.
- Máy ảo Android: phát lại một tuyến GPS, tắt màn hình, buộc dừng rồi mở lại, kiểm tra khôi phục.

**Chặng 2**
- Hàm so khớp (kiểm tra chi tiết, nội suy giờ, loại đường vòng, loại mất tín hiệu, chạy ngược chiều): test thuần với đường tổng hợp.
- Truy vấn PostGIS: test với cơ sở dữ liệu thật trong Docker, kiểm tra đoạn khép kín, chạy nhiều vòng, vùng riêng tư bị cắt.
- Bảng việc: kiểm tra khóa hàng khi chạy song song, thử lại, không nhân đôi thành tích khi làm lại.
- API: test quyền truy cập (404 cho buổi của người khác), giới hạn kích thước, máy chủ tự tính lại quãng đường, làm tròn vị trí.
- Riêng tư: test rằng đường đi không xuất hiện trong bất kỳ phản hồi nào của người khác.

**Tiền lệ trong codebase:** QLCT có `backend/` với test tích hợp NestJS và kiểm thử đồng bộ ở `test/` (fake API với NativeDatabase trong bộ nhớ). Chặng 1 của Triền dùng cùng kiểu.

## Out of Scope

- iOS.
- Bản đồ nền.
- Nhịp tim và thiết bị đeo.
- Kết bạn, bình luận, nhắn tin.
- Dẫn đường theo tuyến.
- Dự báo thời tiết.
- Xem trực tiếp vị trí khi đang chạy.
- Map-matching dựa trên dữ liệu đường.
- Thanh toán.
- Đưa backend lên mạng công khai; chỉ chạy cục bộ bằng Docker Compose trong phạm vi này.

## Further Notes

**Trạng thái hiện tại (ngày 28/12/2026)**
- Chặng 1 đã làm đủ 10 phần: ghi buổi tập, lọc GPS, GPX, khôi phục, dải 3D, mọi màn hình, README, bản APK cài thử. Có 149 test tự động qua.
- Đã thử trên máy ảo: bấm Back khi đang ghi vẫn ghi tiếp, tắt màn hình 3 phút vẫn ghi đủ, buộc dừng app vẫn khôi phục đủ, tắt rồi bật vị trí, chia sẻ và nhập GPX. Chưa thử trên điện thoại thật.
- Chặng 2 (tài khoản, đồng bộ, đoạn đường, xếp hạng) chưa bắt đầu.

**Quyết định đã chốt trong quá trình làm**
- Quy trình: mỗi phần việc một nhánh và một pull request. Khi kiểm tra tự động trên GitHub qua hết thì được tự merge.
- App lấy vị trí thẳng từ Android. Đường mặc định qua dịch vụ của Google báo "GPS tắt" khi người dùng chưa bật Độ chính xác vị trí của Google.
- Khi vị trí bị tắt rồi bật lại, app đăng ký lại. Nếu app đang ẩn thì chờ app hiện lại, vì Android cấm app ẩn bắt đầu ghi vị trí.
- `compileSdk` là 37 vì `permission_handler` yêu cầu.

**Rủi ro cần kiểm tra ngoài trời**
- Ngưỡng lọc chưa thử với GPS thật. Mô phỏng cho thấy quãng đường có thể lệch khoảng 1% đến 9% tùy môn.
- Một số hãng điện thoại tự tắt app nền. Cần thử thật ít nhất một buổi chạy trên điện thoại Android thật.
- Vuốt app khỏi danh sách gần đây thì việc ghi dừng; khôi phục được phần đã ghi nhưng không ghi tiếp được trong lúc app đóng.

**Mục đích**
- Dự án thứ hai trong CV, bên cạnh QLCT.
- Chỉ dùng tên Triền và thiết kế tham khảo khi đã ghi rõ nguồn.
