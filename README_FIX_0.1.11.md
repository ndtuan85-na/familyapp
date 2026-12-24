# FamilyApp v0.1.11 — Đồng nhất giao diện và điều hướng
Nâng cấp từ v0.1.10. Link không đổi https://ndtuan85-na.github.io/familyapp/

## Thay đổi
- Tổng quan và Phiếu: Nhập hàng bên trái, Bán hàng bên phải. Phiếu nhập trước, Đơn bán & giao hàng sau, kể cả thẻ số lượng trên Tổng quan. Tên, biểu tượng và đường dẫn nhất quán.
- Nút Nhập hàng mở thẳng form Nhập hàng; nút Bán hàng mở thẳng form Bán hàng. Loại phiếu được cố định khi mở form. Bỏ thanh chuyển nghiệp vụ và lối tắt quản lý danh sách bên trong form. Quay lại để chọn nghiệp vụ khác, tránh đổi nhầm loại phiếu đang nhập.
- Hai màn hình quản lý riêng: Phiếu nhập và Đơn bán & giao hàng; không chuyển qua lại bằng tab bên trong. Sổ chứng từ và màn hình cũ có hai lối tắt nhập/bán và hai lối quản lý rõ ràng, cùng thứ tự.
- Phiếu nhập mặc định Chờ xác nhận và Mọi ngày (kể cả phiếu cũ), giống nguyên tắc Đơn bán & giao hàng mặc định Chưa giao/Mọi ngày. Có thể lọc Tất cả, Đã xác nhận, Đã hủy, Hôm nay, Một ngày hoặc Khoảng ngày như trước. Bỏ chọn phiếu khi đổi bộ lọc.
- Hai form trên desktop giới hạn chiều rộng vùng nội dung tương đương trang chủ, thanh Lưu cùng chiều rộng; mobile co theo màn hình. Hẹn giao hàng dùng cách gọi thống nhất với danh sách.
- Giữ nguyên xác nhận nhập kho, xác nhận đã giao riêng trong quản lý đơn, dữ liệu, công nợ, tồn kho, xuất CSV và hàng đợi đồng bộ. Không thay đổi Firebase Rules, SQLite, API giao dịch, cấu hình Android hay URL.

## Cập nhật
Sao lưu repo, gửi hết phiếu chờ đồng bộ. Giải nén ZIP vào thư mục gốc repo, ghi đè các file, giữ .git. Commit V 0.1.11 và Push origin. Chờ hai workflow Build Android and Web và Publish Web to GitHub Pages xanh. Mở lại link cũ, kiểm tra phiên bản 0.1.11. Không xóa dữ liệu trình duyệt hoặc cài lại khi còn phiếu chờ.

## Kiểm thử
- 16/16 Node nghiệp vụ, 2/2 Python SQLite, 3/3 Python PWA, 2/2 Node PWA update, 6/6 kiểm tra tĩnh quy trình và điều hướng (29 kiểm tra đạt).
- Kiểm tra YAML, archive ZIP, so sánh byte-for-byte API giao dịch, Store, CloudSync, Firestore rules, báo cáo bán với v0.1.10.
- Bổ sung kiểm thử widget ở 320/390/1024 px để xác nhận vị trí Nhập hàng/Bán hàng và Phiếu nhập/Đơn bán. Chưa thực chạy Flutter test/build, Firebase Emulator hay trên iPhone vì môi trường không có Flutter SDK. Không ghi dữ liệu thử vào hệ thống kinh doanh.
