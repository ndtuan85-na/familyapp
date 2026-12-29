# FamilyApp 9.9.9 Build 999 — Cảnh báo kho hàng
Mở **Trang chủ → Cảnh báo kho hàng** hoặc **Kho → Cảnh báo kho hàng**. Trang chủ cũng có thẻ cảnh báo số mặt hàng cần kiểm tra lượng tồn dựa trên dữ liệu kho đã tải. Chọn Tất cả / Cần chú ý hoặc tìm theo tên mặt hàng.
- Sắp hết: tồn có thể bán lớn hơn 0 và không quá 1 đơn vị chuẩn (kg, lít, cái...).
- Hết hàng: tồn kho thực bằng 0.
- Đã giữ hết: kho vẫn còn hàng nhưng toàn bộ đã được giữ cho đơn chưa giao.
- Tồn lâu: còn tồn thực và từ 15 ngày theo lịch địa phương kể từ lần nhập/xuất thực tế đã ghi sổ gần nhất (kể cả trả NCC hoặc khách trả có nhập lại kho). Đây không phải tuổi/hạn sử dụng từng lô. Không dùng đơn chưa giao hay hoàn hàng không nhập kho để làm mới ngày phát sinh.
- Đủ hàng: tồn có thể bán trên ngưỡng và không thuộc cảnh báo tồn lâu, khi có đủ thông tin lịch sử.
- Cần đối chiếu/thiếu lịch sử: dữ liệu kho không hợp lệ, không có bản ghi tồn, hoặc chưa xác định được ngày phát sinh gần nhất. Không tự đoán số tồn hay ngày.
Mặt hàng có hai cảnh báo sẽ hiển thị cả hai. Cần chú ý được đưa lên trước; các mặt hàng chỉ nằm trong danh mục mà chưa từng có tồn/giao dịch không bị báo hết hàng. Tồn có thể bán = tồn kho thực - lượng đang giữ theo đơn, không ghi lại giao dịch. Cảnh báo có thể chưa mới nhất nếu dùng dữ liệu đệm.
Ngưỡng được đặt thống nhất, cố định để hai vợ chồng dùng đơn giản, không cần cấu hình hay nhập thêm thông tin. Tính trên thiết bị khi mở màn hình, đọc sổ chung hiện có, không thêm Cloud Functions, không thêm collection, không sửa Rules/phiếu/kho hoặc triển khai Firebase. Không gửi push khi đóng ứng dụng. Màn hình chi tiết đọc lịch sử chứng từ khi mở, giống báo cáo kho hiện có; càng nhiều lịch sử càng có thể tăng lượt đọc.
## Cập nhật
Giải nén ZIP, ghi đè source đang dùng (không xóa .git), commit/push lên GitHub. Chờ Actions test/build/deploy; không cần cập nhật Firestore Rules nếu đã chạy bản Spark trước. Giữ Version 9.9.9 Build 999, revision web 20261229-spark-stock-alerts.
## Kiểm thử bản bổ sung
26/26 kiểm tra hợp đồng Python, 5/5 kiểm tra JavaScript đạt. Đã thêm 7 kiểm thử Flutter (5 logic, 2 widget ở 320/390 px) vào thư mục test để CI tự chạy. Môi trường hiện không có Flutter/Dart SDK nên chưa chạy các test Flutter mới hoặc build Web và chưa kiểm tra trực tiếp trên điện thoại. Kết quả build của các bản cũ không phải kết quả build phiên này. Không triển khai dữ liệu thật.
