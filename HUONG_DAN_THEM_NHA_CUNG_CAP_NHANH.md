# FamilyApp 9.9.9 Build 999 — thêm nhanh nhà cung cấp

## Thao tác
1. Vào **Nhập hàng** → **Tìm nhà cung cấp**.
2. Tìm tên có dấu/không dấu hoặc số điện thoại. Nút **Thêm nhà cung cấp mới** luôn ở ngay bên dưới ô tìm kiếm, kể cả khi danh sách trống.
3. Nếu chưa có, bấm nút đó. Tên hoặc số điện thoại vừa tìm sẽ được điền sẵn. Nhập tên (bắt buộc), số điện thoại và địa chỉ (tùy chọn).
4. Bấm **Lưu và chọn**. Nhà cung cấp được tạo trong danh mục chung và tự chọn trên phiếu. Các dòng hải sản, số lượng, giá, tiền đã trả và ngày nhập giữ nguyên.
5. Lưu phiếu nhập như bình thường.

Nút **Thêm nhà cung cấp** bên ngoài cửa sổ tìm kiếm và trong **Sửa phiếu nhập** cũng mở form thêm nhanh. Hủy khi chưa lưu không tạo đối tác. Nếu lưu đối tác rồi hủy phiếu, đối tác vẫn nằm trong danh mục. Thêm đối tác không tự ghi phiếu, tồn kho, công nợ hay sổ quỹ.

Cần mạng để lưu danh mục dùng chung. Đối tác có cùng số điện thoại hoặc gần trùng thông tin được cảnh báo để tránh tạo trùng, không gộp đè vào đối tác cũ. Nếu thực sự là đối tác khác dùng chung số, vào Danh mục để xác nhận. Một lần lưu lại với cùng mã/thông tin sau lỗi kết nối không tạo thêm bản ghi. Cơ chế chống trùng trong luồng thêm nhanh sử dụng transaction Firestore hiện có.

## Triển khai
- Version 9.9.9, Build 999; revision nội bộ 20261229-spark-quick-supplier.
- Giữ các tính năng trước đây, bao gồm định dạng tiền có dấu chấm. Không thay đổi Firebase Rules, Functions, collection hoặc gói Spark. Không sửa dữ liệu production.
- Giải nén ghi đè source vào thư mục repo GitHub, commit và push nhánh main, chờ GitHub Actions hoàn tất. Không cần deploy Firebase mới nếu đang sử dụng bản Spark trước.

## Kiểm thử
- 33/33 kiểm tra hợp đồng Python và 5/5 Node đạt.
- Thêm 4 test Flutter cho chọn/tạo NCC, prefill, lỗi lưu, thử lại, chiều rộng 320/390 px, cùng kiểm tra mới trong emulator cho tạo danh mục, chống trùng, thử lại, không phát sinh công nợ và đồng bộ hai tài khoản.
- Chưa chạy test Flutter/emulator, build web hoặc thử trên iPhone tại môi trường này vì không có Flutter/Dart SDK. Workflow GitHub chạy flutter test trước build; bộ smoke emulator chỉ dùng project demo.
