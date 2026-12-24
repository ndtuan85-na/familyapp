# FamilyApp v0.1.7 (2026-12-24)

## Lỗi được cung cấp
- Web v0.1.6: build Flutter smoke và cài Chromium đều thành công; trình duyệt trả `Unsupported operation: unsupported result null (null)`. Trong sqflite_common, đây là lỗi kết quả mở DB không phải database id hợp lệ. Không phải cảnh báo WASM của flutter_timezone. Chưa xác nhận chính xác nguyên nhân bên trong worker vì môi trường sửa không có Flutter/Chromium build tương ứng.
- Android v0.1.6: nhật ký đính kèm báo lỗi biên dịch Kotlin DSL tại dòng android/kotlinOptions/jvmTarget của app/build.gradle.kts. Cảnh báo Gradle 9.3.1 và AGP 9.1.1 không phải lỗi dừng hiện tại.

## Thay đổi
- Từ source v0.1.6 (không quay lại code cũ). Flutter 3.50.0, Gradle 9.3.1, AGP 9.1.1, Kotlin 2.4.10 và Ubuntu 24.04 giữ nguyên. Cấu hình JVM Java/Kotlin 17, chuyển `kotlinOptions` sang `kotlin.compilerOptions`. Tạm giữ legacy AGP DSL cho các plugin chưa di chuyển và suppress deprecation ở file Gradle app; không bỏ qua dependency validation hay build failure. Gradle wrapper đầy đủ.
- Pin sqflite_common_ffi_web 1.0.2, sqflite_common_ffi 2.3.7+1, sqlite3 2.9.4 cùng thế hệ. `flutter pub get` của CI sẽ cập nhật lockfile cũ; chưa thể tạo lockfile mới thực tế tại đây. Phiên bản Dart tối thiểu của gói web là 3.9.
- Tất cả workflow web tạo lại WASM và worker với `setup --force`; kiểm tra mã magic WASM, ghi hash và phiên bản. Kiểm tra output phát hành có đúng worker/WASM vừa tạo.
- Browser smoke sử dụng /familyapp/ trên loopback giống GitHub Pages; kiểm tra file asset tồn tại, MIME WASM, in thêm thông tin request/console, và bước DB lỗi. Không bỏ qua gate. Test lại tải trang, kiểm tra hàng đợi được lưu qua reload, idempotency, retry, cache và legacy queue. Firebase emulator vẫn tự chọn, không truy cập Firebase thật.
- Không đổi tên DB `seafood_family_v1.db`, schema SQLite, IndexedDB factory, tài khoản, quy tắc Firebase, nghiệp vụ nhập/xuất/tồn/công nợ hoặc đường dẫn GitHub Pages. Không xóa/migrate dữ liệu thật. Khả năng mở IndexedDB đã tồn tại trên thiết bị thực vẫn cần kiểm tra.

## Kiểm thử tại môi trường sửa
- Node.js: 16/16 test nghiệp vụ PASS (tồn kho, công nợ, thu nợ, trả hàng, chống lặp, 1000 hành động mô phỏng).
- Python sqlite3: 2/2 test schema/hàng đợi/cache/legacy PASS, cơ sở dữ liệu thử riêng.
- Kiểm tra cú pháp JS, shell, YAML, ZIP wrapper PASS. Không ghi dữ liệu kinh doanh.
- Chưa thực hiện flutter pub get, flutter test, build APK, build Web, browser SQLite smoke thực, Firebase emulator, GitHub Actions hoặc điện thoại thật: thiếu Flutter/Dart, Android SDK và truy cập tải dependency trong môi trường hiện tại. Phải xác nhận GitHub Actions sau push; không đảm bảo trước khi chạy.

## Cập nhật bằng GitHub Desktop
1. Sao lưu thư mục repository; giải nén ZIP, copy các file/thư mục trong ZIP trực tiếp vào thư mục gốc có pubspec.yaml. Ghi đè cả .github và android (đừng chép vào thư mục lồng nhau). Không xóa .git. Không xóa dữ liệu trang web.
2. GitHub Desktop > Changes: xác nhận các file đã thay đổi, commit `V 0.1.7`, Push origin. Nếu Android báo wrapper chưa được track, xem README_FIX_0.1.6.md.
3. Actions > Publish Web to GitHub Pages: chỉ khi job deploy xanh thì web mới cập nhật. Build Android and Web là workflow độc lập: APK đỏ không tự làm web đỏ. Test isolated Firebase and SQLite có thể chạy thủ công; dùng demo project/emulators.
4. Khi Pages xanh: đóng các tab/PWA FamilyApp đang mở; khởi động lại và kiểm tra version 0.1.7. Không dùng Clear site data hoặc xóa IndexedDB vì có thể mất hàng đợi chưa đồng bộ. Không dùng phiếu giả trên Firebase thật.

## Tài liệu tham khảo
- https://pub.dev/packages/sqflite_common_ffi_web/changelog
- https://pub.dev/packages/sqflite_common_ffi/changelog
- https://github.com/tekartik/sqflite/blob/master/packages_web/sqflite_common_ffi_web/README.md
- https://docs.flutter.dev/release/breaking-changes/android-build-tool-minimum-versions
- https://kotlinlang.org/docs/gradle-compiler-options.html
