# FamilyApp 9.9.9 Build 999 — Xem và xuất đơn chưa giao
## Thao tác
1. Trang chủ hoặc tab Phiếu → **Xem đơn chưa giao** (trong Đơn bán & giao hàng cũng có nút Xem gọn đơn chưa giao).
2. Mặc định **Xem gọn**: Nguyễn Văn A: 1 kg cá thu; 0,5 kg mực.
3. Chọn Mọi ngày, Hôm nay hoặc Khoảng ngày; lọc theo ngày hẹn giao/ngày lập và tên, điện thoại, mặt hàng. Mặc định là mọi ngày để không bỏ đơn quá hẹn.
4. Bấm **Xuất Excel (.xlsx)**. File TamAn_don_chua_giao_...xlsx có mỗi khách một dòng: Tên khách hàng | Danh sách hàng chưa giao | Lưu ý. Tên và nội dung là văn bản, không phải công thức. Web tải file; ứng dụng native mở bảng chia sẻ. Trên iPhone xem ứng dụng Tệp hoặc bảng chia sẻ.
5. **Sao chép danh sách** để gửi Zalo; **Chi tiết đơn** để chỉnh sửa/hủy/xác nhận giao; **Soạn hàng** để tổng hợp mặt hàng cho tất cả khách. CSV chi tiết từng đơn vẫn nguyên.
## Quy tắc
- Chỉ đơn bán có trạng thái máy chủ chưa giao (pending). Không tính đã giao/hủy. Thao tác hủy/xác nhận đang chờ đồng bộ vẫn là pending trên máy chủ và có lưu ý; số liệu đệm có cảnh báo. Phiếu mới chưa được đồng bộ chưa có trong danh sách máy chủ.
- Gộp theo mã khách, không gộp hai khách trùng tên; khách thiếu mã giữ riêng từng đơn. Gộp cùng mã mặt hàng/cùng đơn vị, giữ riêng kg/lít/cái...; số lượng thập phân dùng dấu phẩy. Không cộng sai các đơn vị. Dòng dữ liệu thiếu/sai số lượng không tính vào tổng và có lưu ý.
- Xuất đúng danh sách đã lọc, không chỉ các đơn được tích chọn và không thay đổi tồn kho, quỹ, trạng thái đơn. Nếu tìm mặt hàng, kết quả bao gồm toàn bộ mặt hàng của những đơn khớp bộ lọc, không chỉ mặt hàng tìm kiếm.
- File Excel được tạo ngay trên thiết bị, không gọi Cloud Functions, không thêm thư viện hoặc dịch vụ trả phí. Nếu một danh sách hàng vượt giới hạn 32.767 ký tự của một ô Excel, ứng dụng yêu cầu thu hẹp khoảng lọc thay vì cắt mất dữ liệu.
## Triển khai
Giữ Version 9.9.9 Build 999; revision web 20261229-spark-pending-xlsx.
Giải nén, ghi đè source hiện tại, commit/push GitHub Desktop. Chờ GitHub Actions chạy Flutter test, kiểm tra workbook tạo từ Dart bằng Python, build và deploy Pages. Không cần publish lại Firebase Rules nếu đã dùng Spark Analytics; không đụng vào dữ liệu thật.
## Kiểm tra lần cập nhật này
25/25 kiểm tra hợp đồng Python, 5/5 kiểm tra Node đạt. Đã bổ sung 5 test Flutter về gộp khách, đơn vị, cảnh báo, ZIP/CRC và Unicode/XML, cùng smoke Dart + Python đọc workbook thật trong CI. Flutter/Dart SDK của phiên làm việc trước đã không còn trong workspace; không thể chạy Flutter test, build release hay thử tải file trên điện thoại trong phiên này. Không coi test mới là đã chạy. Các báo cáo kiểm thử Analytics cũ là kết quả của bản trước, không phải kết quả compile của lần thay đổi này.
