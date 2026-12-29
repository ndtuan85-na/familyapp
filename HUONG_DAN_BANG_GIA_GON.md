# TÂM AN · Bảng giá dạng bảng
Version 9.9.9 · Build 999 · revision 20261229-spark-price-table

## Xem bảng giá
- Bấm Bảng giá ở thanh menu dưới. Mỗi hải sản nằm trên một dòng với các cột Tên hải sản (kèm đơn vị), Giá lẻ, Giá sỉ, Có thể bán (kèm tồn thực tế dưới chữ Kho).
- Đơn giá là đồng/đơn vị chuẩn, có dấu chấm phân cách hàng nghìn. Giá lẻ xanh, giá sỉ cam. Dấu — nghĩa là chưa có giá hoặc chưa xác định được tồn. Mức giá lẻ theo ngưỡng số lượng hiện ngay dưới giá lẻ nếu đã cấu hình.
- Chọn Còn trong kho hoặc Tất cả; tìm theo tên/nhóm. Chạm tên hải sản để chỉnh giá như bản trước.
- Nếu màn hình rất hẹp hoặc cỡ chữ trợ năng lớn, kéo bảng ngang để xem thêm; không cắt mất cột.

## Xuất giá cho khách
- Bấm Xuất giá, chọn giá bán lẻ hoặc giá bán sỉ rồi chọn Excel hoặc Ảnh PNG.
- Chỉ lấy danh sách đang hiển thị theo tìm kiếm/bộ lọc, tên, đơn vị, giá chọn và mức bán lẻ theo ngưỡng (nếu xuất lẻ). Không gửi tồn kho, giá vốn hoặc mức giá còn lại.
- Excel có giá dạng số thực, không phải chuỗi; mỗi hàng một mặt hàng. Ảnh tối đa 18 mặt hàng/trang, có thể chọn từng trang để lưu và gửi khách, tránh ảnh quá dài. Trên iPhone/PWA kiểm tra ứng dụng Tệp sau khi tải; gửi thủ công qua Zalo hoặc ứng dụng khác.
- Khi dữ liệu còn từ bộ đệm, nút xuất và sửa giá bị khóa để tránh gửi bảng giá chưa cập nhật.

## Cập nhật
Giải nén source ZIP ghi đè repo hiện tại (giữ .git), commit, push, chờ GitHub Actions kiểm thử và build thành công. Giữ Firebase Spark, không yêu cầu triển khai Functions hoặc thay đổi Rules. Không thao tác dữ liệu production.
Kế thừa toàn bộ tính năng xuất dùng/biếu tặng và theo dõi giá vốn gia đình của bản trước.

## Kiểm thử
39 kiểm tra Python và 5 Node đạt. Bổ sung 4 test Flutter về bảng giá ở 320/390/1024 px, thao tác sửa giá và dữ liệu xuất Excel. Chưa chạy Flutter test/build web/emulator hoặc kiểm thử xuất ảnh thực tế do không có Flutter/Dart SDK trong môi trường này. Kiểm tra GitHub Actions và thử xuất Excel/PNG trên iPhone trước khi sử dụng chính thức.
