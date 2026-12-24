# FamilyApp 0.1.17 (build 18) — Sửa đơn chưa giao

Nâng cấp trực tiếp từ 0.1.16; giữ nguyên URL, cấu hình Firebase, SQLite, Gradle và các tính năng trước đây.

- Đơn bán & giao hàng → Chưa giao (hoặc Quá hẹn) → Sửa đơn. Mở form bán hàng với dữ liệu hiện tại từ máy chủ: khách hàng, dòng hàng/đơn vị/hệ số, số lượng, giá, giảm giá, tiền đã thu, hẹn giao và ghi chú.
- Cho phép thêm/xóa dòng, thay khách, sửa các nội dung trên. Lưu thay đổi không tạo đơn mới, giữ mã/người lập/ngày lập; ghi người sửa, thời điểm và bản trước vào chứng từ audit không ghi sổ. Không cập nhật tồn kho hoặc công nợ cho đến khi xác nhận giao như quy trình cũ.
- Chỉ cho sửa đơn pending trên máy chủ, chưa có chứng từ ghi sổ, không có thao tác tạo/xác nhận/hủy của thiết bị còn chờ. Cần kết nối mạng để đọc và giao dịch sửa; không xếp sửa đơn vào hàng đợi offline. Giao dịch kiểm tra tổng lượng từng mặt hàng và số tiền, kiểm tra phiên bản chống ghi đè giữa hai tài khoản.
- Xác nhận/hủy của bản 0.1.17 lưu phiên bản đơn vào hàng đợi SQLite. Nếu đơn đã thay đổi, yêu cầu cũ bị từ chối; vào Phiếu chờ đồng bộ → Bỏ thao tác, sau đó mở đơn mới nhất. Không xóa đơn máy chủ. Đơn đã giao/hủy không thể sửa bằng chức năng này.
- Cả hai thiết bị phải cập nhật lên 0.1.17 trước khi dùng sửa đơn. Bản cũ không có kiểm tra phiên bản; không dùng song song để xác nhận/hủy đơn vừa sửa. Hãy xử lý hết các thao tác chờ đồng bộ trước khi cập nhật. Dữ liệu cũ chưa có revision được hiểu là 0; không cần migration.
- Kiểm tra GitHub Actions sau commit/push, chạy workflow Test isolated Firebase and SQLite để kiểm thử tình huống hai tài khoản, sửa trùng mã, xung đột phiên bản và đơn đã giao bị khóa.

Kiểm tra tại môi trường hiện tại: 25 kiểm tra Python và 5 kiểm tra JS đạt. Kịch bản Firebase emulator đã được bổ sung nhưng chưa chạy do không có Flutter/Dart SDK; chưa build Flutter Web/APK hoặc kiểm thử iPhone thực tế. Không kết nối/ghi dữ liệu thử vào Firebase thật.
