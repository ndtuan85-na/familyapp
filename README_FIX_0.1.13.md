# FamilyApp v0.1.13 (+14)

Nâng cấp từ source v0.1.12, giữ nguyên link GitHub Pages, Firebase, cấu trúc cơ sở dữ liệu và các chức năng nhập hàng/điều chỉnh phiếu nhập/giao hàng.

## Kiểm tra tồn kho
- Mọi dòng có cùng mã mặt hàng được quy đổi về đơn vị gốc và cộng dồn. Ví dụ tồn 10 kg, dòng 6 kg + dòng 5 kg không lưu được; 6 kg + 4 kg hợp lệ.
- Mỗi dòng hiển thị tồn kho và tổng số lượng của mặt hàng trong cả đơn. Báo đỏ và vô hiệu nút lưu khi vượt tồn.
- Tồn kho dựa trên tồn ghi sổ thực tế, không phải tổng nhập lịch sử; phản ánh đã xuất, điều chỉnh và trả hàng.
- Kiểm tra khi tạo đơn và khi xác nhận giao trong giao dịch Firestore. Đơn chờ giao không giữ hàng; hai đơn chờ riêng vẫn có thể cạnh tranh cùng tồn. Chỉ đơn có đủ tồn khi xác nhận mới được ghi sổ.
- Offline: kiểm tra theo bản tồn lưu trên thiết bị và xác minh lại khi kết nối. Nếu thao tác bị từ chối vì thiếu tồn, vẫn giữ ở Phiếu chờ đồng bộ cho đến khi người dùng xử lý. Có nút Bỏ thao tác khi máy chủ xác minh phiếu tạo chưa tồn tại, hoặc phiếu xác nhận vẫn đang chờ giao. Không xóa phiếu thật và không bỏ thao tác lỗi chưa rõ kết quả.

## Chọn khách từ danh bạ
- Trong Bán hàng bấm Chọn từ danh bạ điện thoại. Trình duyệt hỗ trợ Contact Picker và HTTPS có thể chọn tên/số trực tiếp.
- Safari/PWA iPhone không có Contact Picker. Mở Danh bạ → Danh sách → nhấn giữ danh sách → Xuất → lưu .vcf vào Tệp (nếu thiết bị có lựa chọn này). Nên tạo một danh sách khách kinh doanh riêng. Trong FamilyApp bấm Chọn tệp danh bạ (.vcf), rồi tìm và chọn khách; hoặc nhập/dán thủ công.
- Chỉ lưu tên và SĐT của khách đã chọn khi lưu phiếu. Tệp được xử lý cục bộ, không tải toàn bộ danh bạ lên Firebase. Hỗ trợ vCard UTF-8, tối đa 5 MB/5.000 mục.
- Khi một số điện thoại đã có trong danh mục hiện có (kể cả +84/0), gợi ý chọn khách cũ. Đây không phải ràng buộc duy nhất toàn hệ thống khi hai máy đồng thời tạo khách mới.

## Cập nhật
Giải nén toàn bộ nội dung vào thư mục repository đang dùng, ghi đè file cùng tên, không xóa .git. Commit và Push origin. Chờ cả Build Android and Web và Deploy Web to GitHub Pages thành công; đóng/mở PWA hoặc dùng nút cập nhật khi có phiên bản mới. Không xóa dữ liệu ứng dụng/trình duyệt khi còn thao tác offline.

## Kiểm thử
Các kiểm tra cấu trúc PWA, SQLite SQL, luồng nghiệp vụ Python và JavaScript mock Contact Picker đã chạy cục bộ. Đã bổ sung Dart unit tests cho cộng dồn/quy đổi và vCard, cũng như tình huống vượt tồn trong Firebase emulator smoke. Môi trường hiện tại không có Flutter/Dart SDK; chưa chạy các test Dart, build APK/Web, Firebase emulator, iOS Safari thực tế hay GitHub Actions của bản này. Không ghi dữ liệu vào Firebase kinh doanh. Xem kết quả thực tế của Actions sau Push; workflow emulator chạy thủ công bằng workflow_dispatch nếu cần.
