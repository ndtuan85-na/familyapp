# FamilyApp 0.1.5+6 – Hướng dẫn nâng cấp và kiểm thử
Nguồn: familyapp_v0.1.4_source.zip. Không sử dụng Firebase thật để kiểm thử.

## 1. Build Android
Flutter cố định 3.50.0 stable trong cả ba workflow, Gradle 9.3.1, AGP 9.1.1,
Kotlin 2.4.10, JDK 17. Cấu hình android.builtInKotlin=false và android.newDsl=false
để giữ tương thích với các plugin đang dùng legacy Kotlin/DSL. Không bỏ qua
kiểm tra phụ thuộc của Flutter. JDK 21 chỉ dùng cho Firebase Emulator test.
Tham khảo: https://docs.flutter.dev/release/breaking-changes/android-build-tool-minimum-versions
Không thay đổi applicationId, signingConfig hoặc Firebase config/rules. APK vẫn
ký debug theo source cũ; cần khóa ký ổn định và Firebase Android config thực tế
nếu muốn phân phối APK native. Không thêm google-services.json giả.
Các action checkout/setup-node/setup-java chuyển v5; upload-artifact chuyển v6.
Giữ actions Pages đã hoạt động. Cảnh báo runtime còn lại từ action phụ thuộc
có thể xuất hiện, không đồng nghĩa build thất bại.
pubspec.lock gốc chưa chứa đầy đủ các dependency trong yaml; CI chạy flutter pub get
để resolve. Chưa thể tái tạo lock tại đây do không có SDK.

## 2. Nghiệp vụ và dữ liệu
- Form kiểm tra từng dòng (mã hàng, đơn vị, hệ số, số lượng lẻ <=3 chữ số,
  số tiền nguyên VND), tổng tiền nhập phải >0 như nghiệp vụ xác nhận cũ.
- Tổng tiền và mã phiếu được tính thống nhất trước khi enqueue và trên API;
  số tiền có dấu phân cách, ô chi phí/giảm giá trống được xử lý.
- Khi chuyển nhập/bán, chọn lại mặt hàng để tránh lấy giá của loại phiếu cũ.
- Giữ ID khách mới ổn định theo ID phiếu. Khóa thao tác form khi đang lưu.
- Giao dịch tạo phiếu kiểm tra danh mục trong cùng transaction trước khi ghi.
  Các thao tác tạo/xác nhận/hủy giữ đường dẫn hộ và user ban đầu.
- Mở SQLite một lần đồng thời, tránh timer drain đụng quá trình enqueue,
  xử lý lỗi cache và hiển thị lỗi đọc hàng đợi. Giữ idempotency và dữ liệu gốc.
- Ghi sổ tồn kho, công nợ chỉ sau khi xác nhận phiếu. Giữ các công thức
  giá vốn, phân bổ chi phí, công nợ và nghiệp vụ khác hiện có.
- Không đổi tên database, schema, cache hoặc Firebase rules. Không xóa queue.
  Không sửa các phiếu cũ hoặc tự đồng bộ bỏ qua phiếu lỗi; FIFO giữ nguyên.
  Nếu phiếu cũ bị lỗi vĩnh viễn, phải đối chiếu từng mã trước khi xử lý.
- Dialog lỗi ghi rõ mã giao dịch và công đoạn; kiểm tra danh sách phiếu chờ
  trước khi nhập lại. Không xóa dữ liệu trình duyệt.

## 3. Kết quả kiểm thử tại môi trường chỉnh sửa
- Node.js: 16/16 bài test nghiệp vụ/mô hình đã chạy, đạt.
- Python sqlite3: 2/2 bài test schema/SQL trên DB giả lập đã chạy, đạt. Không
  phải test trình điều khiển SQLite Dart/Web.
- Kiểm tra YAML 3 workflow, JSON config emulator và cú pháp JS: đạt.
- Chưa chạy Flutter analyze, Flutter unit tests mới, build Web/APK, Chromium,
  Firebase Emulator hoặc iPhone thật. Không có Flutter/Dart/Android SDK và
  mạng tải SDK ngoài bị giới hạn tại môi trường hiện tại.
- Không ghi giao dịch, không thay đổi dữ liệu Firebase sản xuất.

## 4. Các bước kiểm thử trên GitHub
1. Sao lưu repo và kiểm tra phiếu chờ đồng bộ trước; không xóa cache/Safari.
2. Giải nén tất cả vào gốc repo hiện có (cùng cấp pubspec.yaml và thư mục
   .github). Không xóa .git, local.properties, keystore hay config riêng.
   Kiểm tra Changes cả file ẩn .github. Commit v0.1.5, Push origin.
3. Build Android and Web: xem Test bookkeeping logic, Build Android APK,
   Build Web bundle. Không có APK mới nếu bước Android vẫn thất bại.
4. Publish Web to GitHub Pages: trước khi publish tự chạy flutter test,
   kiểm tra file SQLite WASM/worker, build app test riêng và Chromium test
   enqueue, retry, cùng ID, owner, cache, legacy queue, reload và ack.
   Nếu test thất bại thì dừng deploy, phiên bản đang chạy vẫn là bản trước.
   Nếu đỏ hãy gửi bước lỗi đầu tiên và log đầy đủ, không bỏ qua bài test.
5. Actions -> Test isolated Firebase and SQLite -> Run workflow (main).
   Workflow chỉ dùng demo-familyapp và Auth/Firestore Emulator loopback,
   fixture giả, không gọi Firebase kinh doanh. Test tạo phiếu, xác nhận hai lần,
   bán nhiều dòng, tồn kho, giá vốn, nợ NCC/khách, queue rỗng sau ack.
   Đây là workflow thủ công, không tự chạy hoặc chặn deploy Pages.
6. Nếu mọi test đạt, mở lại ứng dụng và xác nhận v0.1.5. Kiểm tra phiếu
   cũ theo mã trước khi nhập thật. Thử trên máy và iPhone khi có dữ liệu
   nghiệp vụ thật cần ghi; không tạo giao dịch giả trong hộ kinh doanh.
   Nếu dùng APK, kiểm tra Firebase Android và chữ ký trước khi cài đè.

## 5. Lệnh chạy tại máy có Flutter SDK 3.50.0
flutter --version
flutter pub get
flutter test
flutter analyze
flutter create --platforms=web .
dart run sqflite_common_ffi_web:setup
flutter build web --release --base-href /familyapp/
flutter build apk --release

Các test bổ sung có thể phát hiện lỗi chưa biết; không bảo đảm build hoặc
nghiệp vụ thực tế thành công cho tới khi thấy log kiểm thử tương ứng.
