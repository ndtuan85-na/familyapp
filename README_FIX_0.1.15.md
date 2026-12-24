# FamilyApp v0.1.15 (+16)

Nâng cấp từ source v0.1.14. Tối ưu điều hướng PWA và danh mục đối tác; giữ nguyên URL, Firebase, dữ liệu SQLite, nghiệp vụ kho, nhập/bán, công nợ, đồng bộ.

## Điều hướng
- Thanh dưới: Tổng quan – Phiếu – Kho – Công nợ – Thêm. Công nợ hiển thị trực tiếp trong trang chính, không mở menu trung gian; vẫn đủ Phải thu khách/Phải trả NCC, tìm kiếm, lịch sử, thu/trả và đối soát. Chạm thẻ công nợ ở Tổng quan cũng chuyển đúng tab này.
- Kho: danh mục hải sản, bảng giá, tồn kho.
- Thêm: Khách hàng & nhà cung cấp, Chi phí & lợi nhuận, Cài đặt. Tài khoản ở góc trên như trước. Cài đặt giữ sao lưu JSON, kiểm tra bản sao, hàng đợi đồng bộ, dữ liệu đời cũ, hướng dẫn iPhone. Sổ chứng từ/hoàn hàng vẫn trong Phiếu. Không xóa dữ liệu.
- Các màn hình cũ của ứng dụng vẫn giữ trong mã nguồn; thay đổi điểm truy cập chính.

## Đối tác
- Một màn hình có hai tab Khách hàng/Nhà cung cấp. Tìm tên có/không dấu hoặc số điện thoại, sắp xếp tên.
- Xem tên, điện thoại, địa chỉ và số dư phải thu/phải trả; dữ liệu đệm được đánh dấu, không hiển thị 0 cho đối tác vắng trong dữ liệu đệm. Bấm Xem công nợ vào sổ đối tác, thu/trả theo tổng nợ.
- Bấm tên hoặc menu Sửa thông tin để cập nhật tên, SĐT, địa chỉ. Giữ nguyên mã đối tác và các phiếu/công nợ liên quan; không đổi các bản ghi lịch sử đã lưu. Trường nơi làm việc chỉ hiển thị nếu đã có dữ liệu trước đây.
- Thêm từ danh bạ (trình duyệt hỗ trợ) hoặc tệp VCF trên iPhone như phiên bản trước. Khi lưu, kiểm tra số trùng trong cùng loại đối tác, có cảnh báo và lựa chọn tiếp tục nếu thật sự dùng chung số. Không đảm bảo duy nhất tuyệt đối khi hai thiết bị thao tác đồng thời.
- Xóa từ menu phụ; vẫn áp dụng kiểm tra dữ liệu đang sử dụng của FamilyApi. Sửa đối tác phải tồn tại, không tạo lại đối tác đã xóa.
- Thay đổi danh mục cần mạng để kiểm tra trùng và lưu Firebase. Không thay đổi quy trình offline của phiếu nhập/bán/thu/trả.

## Kiểm thử
28 kiểm tra cục bộ Python/Node (kiểm tra cấu trúc, SQLite SQL, luồng nghiệp vụ, navigation, PWA, JavaScript mock) đạt. Bổ sung widget test điều hướng 320/390/1024 px và emulator test sửa đối tác không đổi công nợ. Môi trường không cài Flutter/Dart, chưa chạy widget test, build APK/Web, Firebase emulator, iPhone thực tế hay GitHub Actions. Không dùng dữ liệu kinh doanh thật.

Cập nhật: giải nén nội dung ZIP vào thư mục repo GitHub Desktop, giữ .git, commit V 0.1.15, Push origin, chờ Actions xanh; đóng/mở lại PWA hoặc bấm Tải lại khi có bản mới.
