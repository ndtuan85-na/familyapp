# Tâm An – Nhóm khách hàng và giao hàng (9.9.9 Build 999)

Nâng cấp trực tiếp từ bản SPARK_PREORDERS. Không đổi phiên bản, không bật Blaze, không triển khai Firebase Functions.

## Sử dụng
- Danh mục → Khách hàng: lọc nhóm; menu từng khách → Đổi nhóm hoặc Sửa. Khách cũ chưa có nhóm xuất hiện ở Chưa phân nhóm; không tự đoán nhóm từ tên.
- Phiếu đặt trước: chọn khách cũ hoặc khách mới, luôn có ô chọn nhóm và + Nhóm mới. Khi lưu phiếu với khách cũ, chỉ cập nhật nhóm danh mục nếu đã chủ động đổi nhóm. Hai người cùng sửa nhóm khác nhau: thông báo xung đột, mở lại phiếu.
- Phiếu bán: chọn khách, bấm thẻ Nhóm khách / khu giao hàng. Nếu khách cũ, Lưu nhóm cập nhật danh mục ngay, kể cả khi chưa lưu phiếu bán. Khách mới lưu nhóm cùng phiếu bán. Đơn chuyển từ đặt trước lấy nhóm khách hiện tại.
- Đơn chưa giao / quản lý đơn bán: lọc nhóm, xem gọn, chi tiết, soạn hàng theo từng nhóm. Nhóm Khu A, Khu B, Khu xạ trị, Ngoại viện, các nhóm tự tạo, cuối cùng Chưa phân nhóm. Đổi nhóm tại đơn chưa giao cũng đổi nhóm danh mục. Mọi đơn chưa giao của khách tự hiển thị theo nhóm hiện tại, không phải sửa từng đơn.
- Đơn đã giao có nhóm được ghi tại lúc xác nhận giao; đơn lịch sử có nhóm snapshot giữ nguyên. Dữ liệu cũ thiếu snapshot dùng nhóm danh mục nếu có, không chạy migration hay ghi đè.
- Chế độ soạn hàng: cộng lượng theo mặt hàng, đơn vị và ghi chú trong từng khu vực, đánh dấu riêng theo khu. Không đánh dấu xác nhận giao khi chỉ soạn.
- Sao chép theo nhóm: dùng đúng tập đơn đang lọc; tiêu đề nhóm và mỗi khách một dòng, có ghi chú hàng. Đặt trước cũng có sao chép theo nhóm, còn Gom hàng gửi NCC giữ tổng nhu cầu theo mặt hàng; chốt hàng loạt vẫn ưu tiên thời điểm lập đơn trước.
- Xuất Excel đơn chưa giao: Nhóm khách | Tên khách | Danh sách hàng | Lưu ý. Một khách một dòng trong mỗi nhóm. Xuất Excel chi tiết đơn bán: nhóm, khách, trạng thái, hàng, giá trị, điện thoại, hẹn giao, lưu ý, mã đơn. CSV cũ có thêm cột nhóm, sắp theo nhóm. Excel có bộ lọc ngay hàng tiêu đề. Bộ lọc nhóm áp dụng cho xuất và sao chép.

## Kiểm soát dữ liệu
Không sửa Firestore Rules, Firebase config, Functions, logic tính tồn thực tế/tồn kê, giá vốn, giá bán, công nợ, quỹ, thu tiền, thanh toán, điều kiện chốt đơn, chống trùng hay các phân quyền hiện hành. Đổi nhóm chỉ cập nhật trường group và updatedAt của khách trong giao dịch Firestore hiện có; thông tin nhóm được lưu trên phiếu, không ghi sổ tài chính hay kho. Không có migration tự động hoặc ghi dữ liệu thật trong quá trình sửa.
Để đổi nhóm cần trực tuyến và tài khoản gia đình hợp lệ. Nếu khác thiết bị vừa đổi nhóm, giải quyết xung đột trước khi lưu tiếp.

## Cập nhật một lần
1. Sao lưu dữ liệu theo cách hiện đang dùng; giữ bản source trước để rollback.
2. Giải nén ZIP tại máy, đưa toàn bộ thư mục/file (kể cả .github) vào repo FamilyApp, giữ đúng cấu hình Firebase của gia đình, commit và push. Không xóa dữ liệu Firebase.
3. Nếu đã dùng bản đặt hàng trước SPARK_PREORDERS, không cần Publish Rules lại: file Rules giống hệt bản trước. Nếu đang dùng phiên bản cũ chưa có preorders, thực hiện đúng bước Publish Rules của HUONG_DAN_DAT_HANG_TRUOC_999.md (không bật Blaze).
4. Chờ GitHub Actions build/test/web deploy xong, mở lại app trên hai máy. PWA dùng revision 20261230-spark-delivery-groups để phát hiện cập nhật dù Version/Build không đổi. Không xóa dữ liệu cục bộ đang chờ đồng bộ.
5. Kiểm tra khách cũ chọn Khu A từ đặt trước; mở Đơn chưa giao trên máy còn lại; chọn Khu A, xuất Excel và sao chép. Kiểm tra soạn hàng, chuyển đặt trước sang đơn bán, kiểm tra thiếu tồn, xác nhận giao và thu tiền với dữ liệu thử nghiệm (không dùng dữ liệu thật để thử tùy tiện).

## Kiểm thử đã chạy
- Dart analyzer: 0 lỗi mức error; còn cảnh báo/info (294 vấn đề tổng cộng, gồm cảnh báo đã có).
- Dart smoke mới: 11 kiểm tra phân nhóm, xung đột, lịch sử, dữ liệu cũ, sao chép, CSV; cả hai Excel mới được mở/kiểm tra cấu trúc ZIP/XML và thứ tự nhóm bằng Python.
- Dart smoke đặt trước (4 nhóm kiểm tra), Excel đơn chưa giao và Excel gom hàng NCC: đạt.
- 39 kiểm thử hợp đồng Python, 5 kiểm thử Node PWA/danh bạ: đạt.
- Đã thêm smoke mới vào workflow Pages để kiểm thử trước khi build.
- Chưa chạy được đầy đủ flutter test, build Web/APK và Firebase emulator trong môi trường hiện tại. Không khẳng định build CI thành công cho revision này trước khi Actions thực sự xanh. Không deploy production.
