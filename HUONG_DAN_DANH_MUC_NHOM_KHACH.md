# Tâm An 9.9.9 Build 999 — Danh mục nhóm khách hàng
## Sử dụng
- Danh mục/Khách hàng & nhà cung cấp → Khách hàng → Quản lý / thêm nhóm khách hàng.
- Chọn Thêm nhóm khách hàng, nhập ví dụ Khu C, Khu D, Khách ngoài bệnh viện, bấm Lưu nhóm.
- Nhóm được lưu ngay cả khi chưa có khách, đồng bộ cho hai máy. Nhóm mặc định và nhóm từng nhập trên khách cũ vẫn hiện, không xóa hoặc sửa dữ liệu cũ.
- Phiếu đặt trước, phiếu bán, form khách hàng, bộ lọc đơn và giao hàng dùng danh mục nhóm chung. Có thể thêm ngay trong form chọn nhóm, rồi chọn và lưu phiếu/khách.
- Thêm nhóm không tự gán khách. Nếu cần, dùng Khách hàng → menu từng khách → Đổi nhóm khách. Nhóm đơn chưa giao dựa theo khách như bản trước. Giữ snapshot nhóm của các đơn đã giao.
- Không có xóa/đổi tên hàng loạt nhóm vì có thể làm sai phân nhóm của khách và lịch sử. Nhóm chưa có khách không gây ra nghĩa vụ tài chính.
- Tên tối đa 60 ký tự, bỏ khoảng trắng thừa, khóa định danh nhất quán không phân biệt hoa/thường; giữ dấu tiếng Việt để không gộp nhầm tên khác. Khi nhóm đã có dùng lại, không tạo trùng giữa hai máy qua luồng này.
- Tạo nhóm độc lập với lưu khách, nếu hủy phiếu/khách sau tạo nhóm thì nhóm vẫn được lưu. Cần mạng. Sao lưu JSON bao gồm customerGroups.

## Triển khai một lần (không nâng cấp Blaze)
1. Sao lưu dữ liệu từ bản đang chạy và giữ ZIP cũ.
2. Mở đúng dự án Firebase Tâm An hiện tại, Firestore Database → Rules; sao chép toàn bộ nội dung firestore.rules trong ZIP mới vào editor Rules, Publish. Không sửa Rules sang test mode và không tạo database mới.
   Lần này Rules có thêm duy nhất match /households/{hid}/customerGroups/{groupId}: chỉ thành viên hộ được đọc, tạo qua marker transaction hiện có, đúng actor/time và trường dữ liệu. Không cho sửa/xóa nhóm. Tất cả Rules cũ giữ nguyên. Nếu không Publish, tạo nhóm mới sẽ báo thiếu quyền và sao lưu bản mới không đọc được toàn bộ.
3. Cập nhật tất cả source ZIP lên GitHub như trước; commit/push, chờ Actions build/test/deploy. Mở lại PWA trên hai máy (revision 20261230-spark-group-catalog).
4. Kiểm tra tạo Khu C chưa có khách trên một máy, xem nhóm trên máy kia, gán khách thử và kiểm tra đơn chưa giao/lọc/Excel. Không thử ghi dữ liệu tài chính thật.
Không deploy Functions, không bật billing. Không thực hiện bước Publish hay ghi dữ liệu thật tự động từ phiên chỉnh sửa mã nguồn.

## Kiểm thử
- Dart analyzer 0 lỗi error, vẫn có warnings/info (305 tổng cộng trước bước thêm danh mục vào sao lưu).
- 45 kiểm tra hợp đồng Python, 5 Node PWA/danh bạ; smoke đặt trước, nhóm và Excel: đạt.
- Thêm test Flutter cho khóa định danh nhóm/kiểm tra tên; thêm test emulator cho nhóm đồng bộ, chống trùng, người ngoài bị từ chối, ghi trực tiếp bị từ chối, cấm sửa nhóm, tồn/quỹ không đổi. Đã kiểm tra cú pháp Node, chưa chạy Firebase Emulator hoặc toàn bộ flutter test/build Web/APK trong môi trường hiện tại; chờ workflow CI.
