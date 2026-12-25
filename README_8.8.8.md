# Tâm An 8.8.8 (build 888)

Nền mã nguồn: FamilyApp_v2.2.3_pages_fix(1).zip do người dùng cung cấp; phiên bản bên trong là 2.2.3, không phải 2.2.4.

- Giữ năm tab chính, đưa thao tác ghi chi phí ra tổng quan, bỏ hai lối vào phiếu trùng trên tổng quan khi đã đăng nhập (giữ thẻ thống kê có thể bấm và badge).
- Nhóm lịch giao và lịch sử trong Phiếu; ưu tiên báo cáo nhập xuất tồn trong Kho; thêm lối vào nhà cung cấp và lịch sử thu/trả trong Thêm.
- Giữ nguyên backend, quy tắc Firestore, workflow GitHub và dữ liệu. Phụ thu vẫn nằm trong đơn bán, chưa có phiếu thu khác độc lập.
- Đồng bộ phiên bản Flutter và PWA 8.8.8+888.

Kiểm tra: 17 backend, 23 kiểm tra tĩnh Python, 5 kiểm tra JavaScript PWA/contact đạt. Chưa chạy Flutter SDK, build Web/APK hoặc kiểm thử iPhone thực tế.

Triển khai: sao lưu, giải nén chép vào dự án, commit Version 8.8.8, push, kiểm tra toàn bộ GitHub Actions trước khi cập nhật hai điện thoại. Không xóa dữ liệu trình duyệt khi còn phiếu chờ đồng bộ.
