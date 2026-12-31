# Cập nhật 9.9.9 Build 999 — Thêm khách nhanh và sao chép từng đơn

Bán hàng → Chọn khách hàng: nút Thêm khách mới cố định trên cùng. Đơn bán & giao hàng: bấm Sao chép đơn gửi khách ngay trên từng đơn chưa giao/đã giao; tên, hàng, số lượng, thành tiền, ghi chú dòng hàng, phụ thu/giảm giá và tổng tiền đã lưu. Không sao chép công nợ hoặc dữ liệu nội bộ. Không đổi Rules hay nghiệp vụ.

# Cập nhật 9.9.9 Build 999 — Mặc định chuyển khoản

Mở thu tiền khách, trả tiền NCC và xác nhận giao có thu tiền: Chuyển khoản là lựa chọn đầu tiên, mặc định. Tiền mặt vẫn chọn được; không thay đổi chứng từ cũ, kiểm soát hoặc Rules của bản danh mục nhóm. Khi xác nhận giao không thu tiền, dữ liệu vẫn giữ quy ước cũ.

# Cập nhật 9.9.9 Build 999 — Danh mục nhóm khách hàng

[Xem hướng dẫn](HUONG_DAN_DANH_MUC_NHOM_KHACH.md). Publish Firestore Rules mới một lần để thêm quyền danh mục nhóm, giữ Spark miễn phí.

# Cập nhật 9.9.9 Build 999 — Tìm và thêm hải sản đặt trước

Xem [hướng dẫn cập nhật](HUONG_DAN_TIM_HAI_SAN_DAT_TRUOC.md). Không thay đổi nghiệp vụ và Firebase Rules.

# Cập nhật 9.9.9 Build 999 — Nhóm khách và giao hàng

[Xem hướng dẫn cập nhật một lần, sử dụng và kiểm thử](HUONG_DAN_NHOM_KHACH_GIAO_HANG_999.md). Giữ nguyên Firebase Spark và Rules của bản SPARK_PREORDERS.

# Cập nhật 9.9.9 Build 999 — Đặt hàng trước

Xem [Hướng dẫn cập nhật, sử dụng và kiểm thử](HUONG_DAN_DAT_HANG_TRUOC_999.md) trước khi push. Cần Publish Firestore Rules mới một lần, vẫn Spark miễn phí.

# Tâm An / FamilyApp 9.9.9 Build 999 — Spark

Bản Spark Analytics: thống nhất Tuấn/Uyên, đầy đủ 6 nhóm phân tích, mục tiêu và số đơn. Dùng Authentication và Firestore Spark miễn phí.

- [Cập nhật từ bản SPARK FREE (không cần đổi Rules)](HUONG_DAN_CAP_NHAT_DASHBOARD.md)
- [Hướng dẫn phân tích kinh doanh](HUONG_DAN_PHAN_TICH_KINH_DOANH.md)
- [Kiểm thử bản Analytics](KIEM_THU_ANALYTICS.md)
- [Kiểm thử bản Dashboard trước](KIEM_THU_DASHBOARD.md)

- [Hướng dẫn triển khai một lần](HUONG_DAN_BAN_MIEN_PHI.md)
- [Kết quả kiểm thử](KIEM_THU_SPARK.md)

Các README phiên bản cũ và thư mục functions/ chỉ giữ để đối chiếu lịch sử; không dùng khi triển khai bản này. Không triển khai Functions, không bật Blaze.

## Xem đơn chưa giao và xuất Excel — 29/12/2026
Trang chủ hoặc tab Phiếu → **Xem đơn chưa giao**. Mặc định Xem gọn:
mỗi khách một dòng, ví dụ "Nguyễn Văn A: 1 kg cá thu; 0,5 kg mực".
Lọc ngày/tên/mặt hàng như trước. **Xuất Excel (.xlsx)** xuất cùng tập đơn đã lọc,
mỗi khách một dòng, hai cột tên và danh sách hàng, thêm cột lưu ý đồng bộ hoặc dòng thiếu dữ liệu.
Xem Chi tiết đơn để sửa/xác nhận/hủy; Soạn hàng để cộng theo mặt hàng toàn danh sách.
Sao chép danh sách để gửi Zalo. CSV chi tiết cũ vẫn giữ.
Xem HUONG_DAN_DON_CHUA_GIAO.md về quy tắc gộp và giới hạn kiểm thử.

## Cảnh báo kho hàng — 29/12/2026
Trang chủ / tab Kho → Cảnh báo kho hàng: sắp hết, hết hàng, đã giữ hết, tồn lâu, đủ hàng và cần đối chiếu. Tồn kê không quá 1 đơn vị chuẩn hoặc 15 ngày không có nhập/xuất thực tế là ngưỡng mặc định. Chỉ đọc dữ liệu hiện có, giữ nguyên toàn bộ nghiệp vụ và Version 9.9.9 Build 999. Xem HUONG_DAN_CANH_BAO_KHO.md.

## Thêm hải sản ngay trong phiếu nhập — 29/12/2026
Trong Nhập hàng → Tìm và chọn hải sản → Thêm hải sản mới. Tự điền tên tìm kiếm, chọn đơn vị, lưu danh mục và tự chọn vào dòng nhập; giữ nguyên các dòng và dữ liệu đã nhập. Cần mạng để lưu danh mục, kiểm tra trùng tên trước khi tạo; không ghi kho/công nợ cho tới khi lưu phiếu nhập. Xem HUONG_DAN_THEM_HAI_SAN_KHI_NHAP.md.
