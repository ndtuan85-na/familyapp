# TÂM AN — sửa lỗi build Version 9.9.9 / Build 999

Revision PWA: 20261229-spark-price-table-buildfix.

## Nguyên nhân đã tái hiện
Dart analyzer trên Flutter 3.50.4 / Dart 3.14.4 báo:
`lib/price_export.dart:23:168 - The getter 'ltr' isn't defined for the type 'TextDirection'.`
Thư viện intl và Flutter cùng có tên TextDirection. Mã dựng ảnh bảng giá tham chiếu nhầm kiểu thay vì dart:ui. Đã sửa thành `ui.TextDirection.ltr`; không thay đổi nội dung bảng giá, Firebase, dữ liệu kho, công nợ hoặc quỹ.

## Cập nhật
1. Sao lưu source đang dùng.
2. Giải nén ZIP mới ghi đè đầy đủ vào repo FamilyApp đang dùng (giữ thư mục .git).
3. GitHub Desktop: kiểm tra Changes, commit và push main. Không Re-run jobs commit cũ vì sẽ vẫn dùng source cũ.
4. Chờ Publish Web to GitHub Pages và Build Android and Web chạy trên commit mới.
5. Nếu cần xem lỗi, chọn job bị lỗi rồi mở bước có dấu X; có thể tải log archive ở menu job/run nếu giao diện không mở log.

Chỉ thay mã xuất ảnh, test, cách hiển thị log test, revision PWA; vẫn giữ Version 9.9.9 Build 999. Không cần deploy Firebase Functions hoặc Rules; không bật Blaze.

## Kiểm chứng
- Dùng Flutter 3.50.4 / Dart 3.14.4 giống GitHub Actions. Tải đủ thư viện đúng pubspec.lock; không đổi phiên bản dependencies.
- Dart analyze: không còn lỗi severity error. Các cảnh báo/lint vốn có không bị vô hiệu hóa.
- Flutter test: 90/90 đạt, bao gồm tạo PNG thật bằng Flutter engine và kiểm tra bảng giá 320/390/1024 px.
- Xuất Excel đơn chưa giao: smoke thực tế đạt.
- Kiểm tra Python 39/39 và Node 5/5 đạt.
- Web release: build thành công, kiểm tra PWA 3/3 đạt, hai tài nguyên SQLite khớp bản gốc. Cảnh báo dry-run Wasm từ thư viện flutter_timezone không chặn build JavaScript của bản hiện tại.
- Android ARM64: đã biên dịch AOT release thành công (app.so ELF ARM aarch64) và build Flutter asset bundle. Chưa xác minh APK hoàn chỉnh bằng Gradle vì môi trường không có Android SDK. Không khẳng định workflow Android xanh khi chưa chạy trên GitHub.
- Không thực hiện triển khai production hoặc thao tác dữ liệu thật.
