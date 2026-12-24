# FamilyApp 0.1.6+7 – CI hotfix

Nguồn: FamilyApp v0.1.5. Bản này xử lý hai lỗi được xác nhận trong log GitHub Actions
commit 1886c00 (Android #43, Pages #37). Không sửa nghiệp vụ nhập/xuất hoặc cấu trúc
dữ liệu, không xóa dữ liệu, không thay đổi Firebase config/rules.

## Nguyên nhân và bản sửa
1. Android: chmod không tìm thấy android/gradlew. Source ZIP cũ chứa đủ wrapper
   nhưng android/.gitignore loại trừ gradlew, gradlew.bat, gradle-wrapper.jar.
   Đã bỏ các quy tắc ignore này; .gitattributes giữ LF cho gradlew, CRLF cho bat,
   và JAR ở dạng binary. Giữ nguyên wrapper jar từ source gốc và Gradle 9.3.1;
   không tải jar lạ. CI kiểm tra đủ bốn file đã được Git theo dõi và có nội dung,
   kiểm tra cú pháp bash/JAR trước khi build. Không bỏ qua build APK.
2. Pages: Playwright 1.56.1 không hỗ trợ Ubuntu 26.04 (ubuntu-latest).
   Cố định ubuntu-24.04 cho cả 3 workflow, Node 22 cho Pages. Giữ nguyên
   Chromium SQLite smoke test và Firebase Emulator test. Không dùng continue-on-error.
3. Flutter 3.50.0 / AGP 9.1.1 / Kotlin 2.4.10 / JDK 17 giữ nguyên. Emulator JDK 21.
   Cảnh báo Wasm dry-run của flutter_timezone trên log không phải nguyên nhân
   bước test thất bại: Flutter đã biên dịch smoke test thành công bằng JS.
4. Chỉ thay đổi nhãn phiên bản ở mã ứng dụng; không sửa logic nghiệp vụ v0.1.5.

## Cập nhật
- Sao lưu và giải nén ZIP vào GỐC repository hiện có, cùng cấp pubspec.yaml.
  Ghi đè cả file ẩn .gitattributes, android/.gitignore và .github/workflows.
  Không xóa .git, key, local.properties hoặc cache/dữ liệu điện thoại.
- Trong GitHub Desktop chọn Repository > Open in Terminal (hoặc PowerShell
  tại gốc repo), chạy:
    git add -f -- android/gradlew android/gradlew.bat android/gradle/wrapper/gradle-wrapper.jar android/gradle/wrapper/gradle-wrapper.properties
    git ls-files --error-unmatch android/gradlew android/gradlew.bat android/gradle/wrapper/gradle-wrapper.jar android/gradle/wrapper/gradle-wrapper.properties
    git status --short
  Cần có đủ bốn đường dẫn khi lệnh ls-files chạy. Chỉ force-add bốn file
  wrapper, không force-add toàn bộ dự án.
- Trở về GitHub Desktop, Commit to main (FamilyApp v0.1.6), Push origin.
  Trên GitHub kiểm tra đủ bốn file thực sự xuất hiện ở nhánh main.
- Chờ Build Android and Web và Publish Web to GitHub Pages. Nếu Pages bị đỏ,
  phiên bản điện thoại chưa cập nhật. Không tạo lại giao dịch cũ chưa đối chiếu.
- Khi Pages thành công, kiểm tra hiển thị v0.1.6 rồi chạy thủ công workflow
  Test isolated Firebase and SQLite; không dùng dữ liệu kinh doanh cho test.

## Kiểm thử tại môi trường chỉnh sửa
- Tạo repository Git mới, core.autocrlf=true, commit toàn bộ source, clone sạch.
  Kiểm tra đủ bốn đường dẫn, hash JAR và LF/CRLF, cú pháp bash, cấu trúc JAR: đạt.
- Kiểm thử Node backend 16/16, Python SQLite contract 2/2: đạt.
- YAML ba workflow, cú pháp JS test: đạt.
- Chưa chạy trực tiếp APK/Web/Playwright/Firebase Emulator trên runner Ubuntu
  24.04 (môi trường sửa không có Flutter, Android SDK, Playwright browser).
  Kết quả GitHub Actions mới là điều kiện xác nhận. Không ghi Firebase thật.
