# TÂM AN — Bảng giá và xuất dùng gia đình
Version 9.9.9 · Build 999 · revision 20261229-spark-price-internal-use

## 1. Bảng giá
- Bấm **Bảng giá** ở thanh menu dưới. Mặc định hiện hàng còn tồn thực tế; bấm **Tất cả** để xem cả hàng hết kho.
- Tìm tên (có dấu/không dấu) hoặc nhóm hàng. Mỗi mặt hàng có giá lẻ màu xanh, giá sỉ màu cam, theo đơn vị chuẩn; hiện thêm mức giá lẻ theo ngưỡng số lượng nếu đã cấu hình.
- Tồn thực tế là số hàng còn trong kho. Có thể bán là số hàng còn sau khi trừ đơn chưa giao.
- Bấm bút để sửa giá lẻ/sỉ. Không thay đổi giá vốn, số lượng tồn hoặc giá của chứng từ cũ; lịch sử giá tự ghi. Mức giá lẻ theo ngưỡng vẫn sửa ở danh mục như trước.
- Hàng cũ chưa cấu hình giá sỉ tiếp tục dùng giá lẻ mặc định. Dữ liệu đệm khi mất mạng được báo rõ.

## 2. Hàng để ăn hoặc cho người nhà
- Vào **Kho > Xuất dùng / biếu tặng**, hoặc vào Phiếu và chọn cùng chức năng.
- Chọn hải sản, nhập số lượng theo đơn vị chuẩn (ví dụ 0,5 kg), chọn Gia đình sử dụng hoặc Biếu tặng người nhà, ghi chú nếu cần.
- Xem giá vốn dự kiến, bấm Ghi phiếu xuất dùng, xác nhận. Mỗi phiếu có một mặt hàng; nhập phiếu tiếp nếu cần xuất mặt hàng khác.
- Giá vốn chính thức tính tự động tại thời điểm ghi phiếu theo giá vốn bình quân tồn kho, làm tròn đến đồng; không dùng giá bán lẻ/sỉ.
- Giao dịch Firestore kiểm tra tồn có thể dùng mới nhất và trừ số lượng, giá trị tồn kho nguyên tử. Không đụng hàng đã giữ cho khách, không tạo đơn bán, không phát sinh doanh thu, công nợ hoặc thu/chi tiền. Khi mất phản hồi, mở lại màn hình và bấm Kiểm tra / thử lại; mã phiếu được lưu tại chỗ trước khi gửi để chống ghi trùng. Cần mạng để ghi sổ.
- Lịch sử riêng hiện lý do, tên mặt hàng, lượng, giá vốn, người thao tác, thời gian và mã phiếu. Phiếu đã ghi không sửa/xóa trong màn hình này.

## 3. Chi phí hàng đã ăn / cho biếu
Vào **Phân tích kinh doanh** hoặc **Chi phí & lợi nhuận**, chọn kỳ tương ứng. Xem riêng giá vốn gia đình sử dụng, giá vốn biếu tặng, tổng giá vốn xuất dùng và lãi còn lại sau sử dụng/biếu. Đây là khoản rút hàng cho gia đình, không phải chi phí hoạt động; lợi nhuận kinh doanh và dòng tiền vẫn theo nghiệp vụ thực. Không nhập khoản này lần nữa vào Chi phí.
Ví dụ minh họa: nhập 5 kg cá giá vốn 100.000 đ/kg; giữ 1 kg cho khách; gia đình ăn 0,5 kg. Tồn thực tế còn 4,5 kg, có thể bán 3,5 kg, giá vốn ăn 50.000 đ. Nếu lợi nhuận kinh doanh kỳ đó 300.000 đ, số còn lại sau sử dụng là 250.000 đ (không đồng nghĩa tiền mặt còn lại). Hàng biếu tính tương tự. Báo cáo kho có cột xuất dùng riêng.

## 4. Cập nhật một lần
1. Sao lưu dữ liệu và thư mục repo trước khi cập nhật.
2. Giải nén toàn bộ ZIP ghi đè source repo GitHub hiện tại (giữ .git); kiểm tra diff, commit, push nhánh main. Chờ workflow GitHub Actions kiểm thử và build web thành công trước khi dùng.
3. Mở ứng dụng ở cả hai máy, cập nhật phiên bản mới theo thông báo nếu có.
4. Giữ gói Spark miễn phí hiện tại, không bật Blaze, không triển khai Cloud Functions. Không đổi Firebase Rules nếu bộ rules của bản Spark đang hoạt động đã được cài đúng. Không có thao tác triển khai hoặc sửa dữ liệu production trong lần bàn giao này.

## 5. Kiểm thử / giới hạn
- 38/38 kiểm tra hợp đồng Python (chạy từng script, PWA trên thư mục web), 5/5 Node đạt.
- Đã thêm ba test Flutter về giá vốn, tồn kê, phân loại chi phí, giới hạn kỳ và báo cáo; mở rộng kiểm thử giao diện và smoke Firebase demo. Các kiểm thử Flutter mới và cũ, build web và emulator chưa chạy được tại môi trường bàn giao vì thiếu Flutter/Dart SDK. Chưa kiểm chứng trên điện thoại thực.
- Không bổ sung dịch vụ trả phí. Spark vẫn có hạn mức miễn phí; giao dịch cần kết nối. Kiểm soát sử dụng giao dịch Firestore cùng rules Spark sẵn có; không khẳng định chống được mọi thao tác từ client sửa đổi.
- Khuyến nghị xem GitHub Actions xanh trước khi đưa vào sử dụng. Không thêm sửa/xóa phiếu xuất dùng đã ghi để tránh lệch kho; nếu ghi sai cần đối chiếu trước khi thực hiện điều chỉnh.
