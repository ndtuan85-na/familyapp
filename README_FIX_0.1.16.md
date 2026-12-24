# FamilyApp 0.1.16 (build 17) — mobile-first, công nợ, danh bạ, giảm giá

## Nâng cấp
- Giữ nguyên đường dẫn GitHub Pages /familyapp/, tài khoản, household, dữ liệu SQLite/Firestore, quy tắc xác nhận bán và nhập ngay.
- Màn hình bán ưu tiên đơn quá hẹn rồi hẹn gần nhất; lọc, tìm không dấu, sắp theo ngày lập hoặc thành tiền. Tổng quan có lối tắt đến đơn quá hẹn.
- Công nợ tách phải thu/phải trả, lọc 7/30 ngày từ phiếu còn nợ cũ nhất, sắp theo số tiền hoặc tuổi nợ. Đây không phải hạn trả tiền cam kết vì dữ liệu cũ không có ngày đến hạn.
- Kho tìm không dấu, sắp theo tên/giá trị tồn; phân biệt tồn chưa xác minh từ dữ liệu đệm. Đối tác có sắp xếp theo số nợ.
- Form sử dụng chiều ngang thực tế, nút tối thiểu 44/48 logical pixels, bo góc, màu viền, chip trạng thái, thanh lưu ẩn khi bàn phím mở. Không dùng zoom cố định hoặc tắt phóng to chữ hệ thống. Form tạo phiếu nhập có tìm NCC theo tên hoặc số điện thoại.
- Mở danh bạ bằng Contact Picker nếu trình duyệt hỗ trợ. Safari/PWA trên iPhone không có API trong cấu hình hiện tại. Xuất vCard một lần rồi nhập, bấm Lưu danh bạ trên máy (tự nguyện); lần sau tìm không dấu hoặc theo từng số. Chỉ tên/số khách được chọn đồng bộ lên hệ thống kinh doanh. Xóa bản danh bạ cục bộ bất cứ lúc nào; bản này không đồng bộ hai thiết bị và không tự cập nhật khi sửa danh bạ iPhone.
- Một liên hệ có nhiều số, sửa tên và nhập thêm số phân cách bằng dấu /. Dùng chuỗi phone tương thích chứng từ cũ. Kiểm tra trùng theo từng số nội địa/quốc tế.
- Giảm giá nhập phân bổ theo dòng, giảm giá vốn lẫn công nợ; chỉnh sửa và trả hàng dùng phần giảm giá gốc. Phí trả NCC vẫn cộng công nợ/giá vốn như bản trước. Phí xe/hao phí trả bên ngoài là chứng từ chi phí hoạt động riêng, có lối tắt ghi từ màn hình nhập/bán, không tăng nợ NCC; không ghi trùng khoản. Hao hụt vật lý hàng hóa không tự giảm tồn do ghi chi phí.
- Không thay đổi schema hoặc xóa dữ liệu. Các dòng cũ thiếu allocatedDiscountVnd được hiểu là 0.

## Cài đặt
1. Sao lưu repo hiện tại và xuất sao lưu dữ liệu ứng dụng, kiểm tra các phiếu chờ đồng bộ trên cả hai điện thoại.
2. Giải nén ZIP, chép nội dung (bao gồm .github, android, web) vào thư mục repo hiện tại; không xóa thư mục .git.
3. GitHub Desktop → Changes → Commit to main → Push origin.
4. Actions: chờ hai build Android/Web và Publish Web đều xanh. Chạy thêm workflow Firebase/SQLite độc lập và iOS WebKit nếu có.
5. Cả hai điện thoại cập nhật bản 0.1.16 trước khi tạo/sửa/trả phiếu có giảm giá nhập. Bản cũ không biết tính giảm giá nhập nên không dùng song song với bản mới cho chứng từ đó. Không xóa dữ liệu web hay gỡ PWA khi còn phiếu chờ.
6. Kiểm tra bản trên thanh tiêu đề. URL cũ giữ nguyên.

## Kiểm thử
- Đã chạy 23 kiểm tra Python (PWA, điều hướng, nhập/bán, công nợ, SQLite bằng môi trường thử) và 5 kiểm tra JS; tất cả đạt.
- Thêm kiểm thử Flutter cho ưu tiên đơn, tuổi nợ, phân bổ giảm giá, đối chiếu công nợ và danh bạ nhiều số. Thêm kịch bản emulator loopback mô phỏng giảm giá khi nhập/sửa/trả.
- Không có Flutter/Dart SDK, máy iPhone, Android SDK, Firebase emulator thực thi trong môi trường hiện tại. Chưa chạy flutter test/build, emulator, WebKit hoặc kiểm thử giao diện trên điện thoại thật. Không ghi dữ liệu thử vào Firebase thật. CI hiện hữu sẽ chạy các bước test/build khi đẩy code; không bỏ qua các test để xuất bản.
