# FamilyApp Tâm An v0.1.8 – PWA dành cho kinh doanh gia đình
Ngày 24/12/2026. Nền: v0.1.7 (người dùng đã xác nhận cả Android/Web và GitHub Pages xanh tại commit d81b584).

## Sử dụng hàng ngày
- Tổng quan: nút Nhập hàng và Bán hàng riêng. Chỉ hiển thị sổ chung: doanh thu thuần trong ngày, lợi nhuận tạm tính, chi phí, công nợ, giá trị tồn và số phiếu chờ xác nhận. Các số liệu từ dữ liệu đệm được ghi chú, không giả định số liệu máy chủ chưa tải là 0.
- Phiếu: tạo phiếu, theo dõi nhập/đơn giao, xác nhận, hủy, sổ chứng từ/hoàn hàng, lịch giao hàng và hàng đợi đồng bộ.
- Kho: lọc theo tên, chỉ hiện hàng còn tồn (có thể bỏ chọn), xem tồn theo đơn vị chuẩn và giá bán. Không cộng kg/con/thùng thành một số lượng vô nghĩa.
- Thêm: đối tác, chi phí/lợi nhuận, công nợ, bảng giá, sao lưu, sổ thiết bị đời cũ và hướng dẫn cài iPhone.
- Phiếu nhập/bán: giá trị tiền cập nhật khi nhập; nút lưu dưới màn hình. Chỉ cần chọn đối tác, chọn mặt hàng, nhập số lượng và giá. Đơn vị chuẩn và hệ số 1 được tự điền; đơn vị đã cấu hình được chọn trong danh sách. Hệ số cố định tự điền; loại quy đổi thực tế (-1) vẫn phải nhập. Khi đổi sang đơn vị khác, nhập lại đơn giá của đơn vị đó để tránh nhầm giá/kg với giá/thùng. Đơn giá, số lượng, tỷ lệ, công nợ và xác nhận vẫn theo thuật toán v0.1.7. Khi giá bán hiện tại đã có, có thể bấm để sửa; 0 giữ giá bán hiện tại khi xác nhận nhập. Chi phí thu mua/giảm giá là ô mở rộng nếu có; thông tin đã nhập không bị bỏ qua khi ẩn. Thanh toán đủ và chưa thanh toán là thao tác nhanh. Không lưu phiếu sai.
- Thêm đối tác: tên, điện thoại, các trường địa chỉ/nơi làm việc vẫn giữ nhưng đặt ở phần tùy chọn.
- Không loại bỏ nghiệp vụ, không xóa danh mục hoặc dữ liệu; chuyển chức năng ít dùng vào Thêm. Sổ cũ được giữ để đối chiếu, không làm nguồn báo cáo mặc định.

## Hai vợ chồng sử dụng chung dữ liệu
Mỗi iPhone cài cùng địa chỉ ứng dụng, đăng nhập bằng email/mật khẩu riêng. Tài khoản phải thuộc cùng householdId.
1. Nếu chưa tạo tài khoản thứ hai: quản trị viên vào Firebase Console đúng project hiện tại > Authentication > Users > Add user, tạo email/mật khẩu riêng, lấy UID vừa tạo.
2. Firestore Database > collection members > tạo document ID chính xác bằng UID mới, field householdId kiểu string bằng đúng giá trị householdId của tài khoản đang dùng. Không tự đổi mã hộ, không tạo DB/project khác, không công khai Rules.
3. Hai người mở FamilyApp, đăng nhập và xem cùng danh mục/tồn kho/công nợ. Mỗi giao dịch đã ghi createdBy/confirmedBy theo UID; hiển thị Bạn/Thành viên khác trên màn hình phiếu (không giả tên người). Hộ khác không được đọc theo Rules hiện có.
4. Phiếu lưu ở trạng thái chờ xác nhận; xác nhận hàng thực sự nhập/xuất mới tác động sổ và tồn kho. Phiếu chưa có mạng được giữ trong SQLite trên thiết bị đang dùng, chỉ thiết bị đó có thể gửi lại khi có mạng. Hai máy không thể thấy phiếu chưa gửi từ nhau.
5. Không chia sẻ mật khẩu. Bản 0.1.8 xóa giá trị mật khẩu từng lưu dạng plaintext trong SharedPreferences, chỉ nhớ email theo lựa chọn. Firebase tiếp tục giữ phiên đăng nhập theo cơ chế của nó. Đăng xuất được chặn khi còn giao dịch chờ trên thiết bị để tránh nhầm chủ sở hữu. Có thể cần đăng nhập lại nếu cài biểu tượng mới.

## PWA trên iPhone
- web/index.html, manifest.json, icon 180/192/512, maskable, giao diện mở đầu Tâm An và safe-area.
- Cài Safari > Chia sẻ > Thêm vào màn hình chính > Mở dưới dạng ứng dụng web (nếu phiên bản iOS có tùy chọn) > Thêm.
- Trước khi thêm biểu tượng hoặc đổi cách mở app, đồng bộ hết phiếu đang chờ trong bản Safari đang dùng. Safari và app ở màn hình chính có thể dùng vùng lưu trữ/phiên riêng. Không xóa dữ liệu trang web/IndexedDB để cập nhật.
- Bản mới đọc metadata version trên cùng tên miền khi mở hoặc quay lại trang chính; người dùng chủ động tải lại khi đã lưu xong. Không tự tải lại khi đang nhập phiếu.
- Không thiết lập service worker cache toàn bộ ứng dụng ở bản này để tránh hồi quy lỗi worker/WASM cũ. PWA mở toàn màn hình và có hàng đợi offline khi app đang chạy; mở nguội khi mất mạng chưa được đảm bảo. Không tuyên bố App Store/native, không cần phí Apple.
- Giữ nguyên thư viện SQLite Web, Gradle Wrapper, Flutter 3.50.0 và Ubuntu 24.04 từ v0.1.7. Web platform đã được đưa vào repo, vì vậy CI không chạy flutter create ghi đè template nữa.

## Cập nhật repository
1. Sao lưu repository; giải nén ZIP và ghi đè các file vào đúng thư mục gốc có pubspec.yaml. Copy cả web, .github, lib, tool, test, Android. Giữ .git, không sửa dữ liệu Firebase.
2. GitHub Desktop > Commit to main (V 0.1.8) > Push origin.
3. Chờ cả Publish Web to GitHub Pages và Build Android and Web màu xanh. Các workflow đó giữ smoke Chromium SQLite. Nếu đỏ, dừng kiểm thử nghiệp vụ thực tế và sao chép log bước lỗi.
4. Tùy chọn chạy thủ công workflow Test PWA SQLite in WebKit (iOS-like), kiểm tra SQLite trong WebKit trên Linux; không đồng nghĩa với Safari trên máy thật. Chạy workflow Test isolated Firebase and SQLite để kiểm tra hai email khác nhau lấy chung dữ liệu, không truy cập Firebase thật.
5. Khi Pages xanh, vào https://ndtuan85-na.github.io/familyapp/ và kiểm tra v0.1.8. Nếu bản cũ vẫn hiện hãy đóng/mở hoặc tải lại, không xóa storage khi còn phiếu pending.

## Kết quả kiểm thử ở môi trường chỉnh sửa
- 16/16 Node.js test nghiệp vụ, gồm đồng thời hai người bán/thu nợ, idempotency, trả hàng và mô phỏng 1000 thao tác.
- 2/2 Python SQLite schema/hàng đợi/cache/legacy.
- 3/3 Python kiểm tra manifest, scope, icon, version.
- 2/2 Node.js kiểm tra logic đọc version (mock HTTP), không tự reload, xử lý offline.
- Kiểm tra cấu trúc YAML, cú pháp JS/shell, file JAR Gradle.
- V2 API, Store, Firebase options, Firestore rules, Android build.gradle và phiên bản dependency giữ nguyên byte-for-byte so với 0.1.7; không có thay đổi schema.
- Chưa thể chạy Flutter test/build Web/APK, test dashboard/widget mới, Chromium thực, WebKit thật, Firebase Emulator hay iPhone thật: không có Flutter/Dart SDK và browser binary khả dụng ở môi trường này. Đã thử Chromium nhưng launcher báo thiếu /usr/lib/chromium/chromium. Các bài Dart mới và smoke 2 tài khoản được cung cấp cho GitHub Actions; chưa thực chạy. Không ghi dữ liệu kiểm thử vào Firebase kinh doanh.
- Report ngày được tính theo múi giờ địa phương trên thiết bị giống bản trước; dùng cùng múi giờ Việt Nam trên cả hai iPhone. Báo cáo lợi nhuận tạm tính và các nghiệp vụ tài chính chưa thay đổi.
