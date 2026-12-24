# FamilyApp Tâm An v0.1.18 – Chọn hàng và đối tác nhanh hơn

Nâng cấp trực tiếp từ v0.1.17. Không đổi URL, dự án Firebase, cấu trúc SQLite,
quy tắc Firestore, tính công nợ/tồn kho hoặc quy trình xác nhận giao hàng.

## Điểm mới
- Có gợi ý ngay khi mở danh sách chọn khách, nhà cung cấp, mặt hàng, không tự bật bàn phím.
- Khi gõ: tìm không dấu, tên một phần, các từ đảo thứ tự, chữ cái đầu của tên,
  nhóm hàng; tìm từng số điện thoại, kể cả nhiều số và số Việt Nam dạng +84/0.
- Ưu tiên đúng tên trước, sau đó lịch sử: khách mua/nhà cung cấp giao dịch nhiều,
  giao dịch gần đây; mặt hàng từng giao dịch với đối tác đang chọn.
- Lịch sử tính từ phiếu đã ghi sổ và mỗi hàng chỉ tính một lần trên mỗi phiếu;
  đọc Firestore chung của gia đình hoặc bộ nhớ đệm SQLite khi chưa có dữ liệu xác
  nhận từ máy chủ. Không có thêm ghi thông tin vào hệ thống.
- Trong phiếu bán, hiện giá và lượng tồn lúc mở bộ chọn (ghi rõ tồn gần nhất
  khi lấy dữ liệu đệm); giữ kiểm tra tồn kho tại các bước lưu/xác nhận.
- Nút xóa tìm kiếm, đếm kết quả, thêm khách mới từ ô tìm kiếm, tách trường tên/SĐT.
  Không tự chọn kết quả hoặc tự tạo khách.
- Áp dụng bộ tìm kiếm mới trong danh mục, kho, đơn giao hàng, danh bạ đã nhập,
  và những màn hình đang dùng CustomerSearch.

## Cập nhật
Sao lưu repository hiện tại. Giải nén toàn bộ vào thư mục repository FamilyApp
(giữ thư mục .git); dùng GitHub Desktop commit v0.1.18, push origin; đợi
Actions build và publish GitHub Pages hoàn thành màu xanh. Mở lại PWA trên
iPhone (có thể cần bấm cập nhật). Không xóa dữ liệu trang web/dữ liệu ứng dụng.

## Kiểm thử
- PASS: 25 kiểm tra Python contract, 5 kiểm tra JS hiện có.
- Bổ sung 4 test Dart cho tìm kiếm, chuẩn hóa số điện thoại, ưu tiên kết quả,
  thống kê giao dịch; chưa chạy do không có Flutter/Dart SDK tại máy đóng gói.
- Chưa chạy build Flutter Web/APK, Firebase emulator, WebKit hoặc iPhone thật.
  GitHub Actions có sẵn bước flutter test; không bỏ qua bước kiểm thử.
- Không đăng nhập hay ghi dữ liệu thử vào hệ thống kinh doanh thật.
