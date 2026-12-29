# FamilyApp — Version 9.9.9, Build 999
## Sửa định dạng tiền trên toàn bộ biểu mẫu

- Khi gõ 530600, màn hình hiện 530.600. Gõ 1300000 → 1.300.000.
- Bấm Thanh toán hết nợ / Thu đủ / Thanh toán đủ: tiền được điền có dấu chấm ngay, không cần gõ lại.
- Khi chọn hải sản, đổi loại giá, đơn vị, mở lại phiếu nhập hoặc đơn chưa giao: giá và các khoản tiền tự điền đều qua bộ định dạng.
- Các ô giá nhập, giá bán lẻ/sỉ, giá theo ngưỡng, phí, phụ thu, giảm giá, thu tiền khách, trả NCC, xác nhận giao hàng, chi phí, chuyển quỹ/điều chỉnh và mục tiêu doanh thu/lợi nhuận dùng chung định dạng. Ô số lượng/hệ số và số điện thoại giữ nguyên.
- Dấu chấm là ký hiệu hiển thị hàng nghìn. Không ghi dấu chấm vào dữ liệu tiền VND đã lưu, không đổi công thức tính toán, tồn kho hoặc công nợ.

## Cập nhật
1. Sao lưu thư mục GitHub hiện tại, rồi giải nén ghi đè toàn bộ mã nguồn vào đúng thư mục repository.
2. Dùng GitHub Desktop commit và push lên nhánh main. Chờ workflow Publish Web to GitHub Pages chạy thành công.
3. Mở lại ứng dụng khi đã có mạng; nếu cần chọn cập nhật rồi đóng/mở PWA.

Giữ Version 9.9.9 Build 999; revision nội bộ 20261229-spark-money-format giúp nhận biết bản web mới. Không thay đổi Firebase Rules, Functions, collection, dữ liệu thật hoặc gói Spark miễn phí; không cần triển khai Firebase cho sửa đổi này nếu đã dùng bản trước.

## Kiểm thử
- 30/30 kiểm tra hợp đồng Python (bao gồm 3 kiểm tra mới về định dạng và 2 kiểm tra SQLite).
- 5/5 kiểm tra Node về PWA, danh bạ.
- Thêm 3 test Flutter về dữ liệu tự điền, gõ/xóa/dán giữa chuỗi, widget thu đủ tiền và số lượng thập phân. Chưa chạy vì máy thực thi không có Flutter/Dart SDK; GitHub Actions được cấu hình chạy flutter test trước build.
- Chưa build web và chưa kiểm thử trực tiếp trên iPhone ở lượt này.
