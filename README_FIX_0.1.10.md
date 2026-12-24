# FamilyApp v0.1.10 — Tách tạo đơn và xác nhận giao hàng
Nâng cấp từ source 0.1.9. Link giữ nguyên: https://ndtuan85-na.github.io/familyapp/

## Quy trình
1. Vào Bán hàng, nhập đơn như trước rồi bấm Lưu đơn hàng. Không chọn trạng thái giao; đơn mới mặc định pending (Chưa giao).
2. Vào Đơn bán & giao hàng trên Tổng quan hoặc Phiếu. Mặc định xem tất cả đơn chưa giao kể cả đơn từ ngày trước.
3. Khi khách đã nhận hàng, bấm Xác nhận đã giao ngay dưới đơn; hộp thoại hiện tên khách và thành tiền với đơn lẻ. Xác nhận lần nữa để tránh bấm nhầm. Có thể chọn nhiều đơn nếu đã giao tất cả. Đơn đã giao không còn nút xác nhận. Đơn chưa giao có thể hủy ở phần chi tiết.
4. Sau khi máy chủ xác nhận, đơn chuyển từ pending sang confirmed, hiển thị Đã giao trong bộ lọc và CSV, ghi tồn kho, doanh thu và công nợ theo cơ chế giao dịch nguyên tử sẵn có. Nếu mất mạng, chỉ thao tác chờ đồng bộ trên thiết bị, không báo đã giao trên máy chủ. Khi thiếu tồn/đồng bộ lỗi, kiểm tra Phiếu chờ đồng bộ.
5. Hai tài khoản cùng householdId xem cùng danh sách đã đồng bộ. Người lập và xác nhận được ghi dấu theo UID. Không cần đổi UID hay project.
6. Giữ các bộ lọc Chưa giao, Đã giao, Quá hẹn, Đã hủy, Tất cả; tìm tên, điện thoại, mặt hàng; lọc khoảng ngày và xuất CSV theo danh sách đang xem. Chọn ngày xác nhận giao để xem đơn đã giao trong ngày.

Đơn cũ confirmed tiếp tục được xếp vào Đã giao, không xác minh lại lịch sử nhận hàng. Chưa giao chưa giảm tồn/chưa ghi sổ và không tự giữ tồn. Không thêm trạng thái đang giao hoặc thay đổi cơ chế kế toán. Không sửa schema, Firestore Rules, Android toolchain, dependency hay dữ liệu hiện có.

## Cập nhật
Sao lưu và đồng bộ hết giao dịch chờ trước khi thay source. Giải nén đúng thư mục gốc repo (có pubspec.yaml), ghi đè file, giữ .git, bao gồm .github, lib, tool, test, web, android. Commit V 0.1.10, Push origin. Chờ Build Android and Web và Publish Web to GitHub Pages xanh rồi mở lại URL, kiểm tra phiên bản 0.1.10. Không xóa dữ liệu web hay cài lại ứng dụng nếu còn giao dịch chờ.

## Kiểm thử
- Node nghiệp vụ: 16/16; Python SQLite: 2/2; Python PWA: 3/3; Node PWA update: 2/2; kiểm tra tĩnh tách luồng tạo/xác nhận: 3/3. Tổng 26 kiểm tra đạt. Kiểm tra YAML, ZIP.
- Kiểm tra tĩnh mới chạy trong hai workflow GitHub Actions. Smoke Firebase demo được bổ sung kiểm tra không tạo chứng từ ghi sổ và không ghi công nợ khi chỉ lưu đơn; sau đó tài khoản khác xác nhận, kiểm tra tồn/công nợ và xác nhận lặp. Chỉ dùng emulator loopback, không kết nối dữ liệu thật.
- Flutter SDK không có trong môi trường chỉnh sửa, chưa thực chạy Flutter test, build Web/APK, Firebase Emulator hoặc iPhone thực tế. Không ghi dữ liệu thử vào kinh doanh.
