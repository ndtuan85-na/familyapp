# FamilyApp — Version 9.9.9 · Build 999
## Bản Spark miễn phí: Tuấn & Uyên, biểu đồ phân tích
Bản này nâng cấp trực tiếp từ bản SPARK FREE đã sửa lỗi Functions và phân quyền Firestore. **Không triển khai Cloud Functions, không bật Blaze, không đổi project, không đổi tài khoản, không xóa dữ liệu.** Firestore Rules giữ nguyên từng byte so với bản SPARK FREE.

### Cập nhật một lần
1. Đồng bộ hết phiếu chờ và sao lưu dữ liệu trước khi cập nhật. Không xóa cache/hàng đợi.
2. Giải nén toàn bộ ZIP vào thư mục repo FamilyApp đang dùng. Chép đè source, giữ nguyên thư mục .git; nhớ chép cả thư mục ẩn .github. Commit và Push main trên GitHub Desktop.
3. Chờ GitHub Actions Publish Web to GitHub Pages thành công. Đóng/mở app trên cả hai điện thoại và chấp nhận cập nhật nếu có. Không cần thay đổi Firebase Rules nếu đang dùng bản SPARK FREE và đã Publish Rules đúng.
4. Mở Sổ quỹ và lịch sử giá. Tên hai quỹ tự đổi thành Quỹ Tuấn, Quỹ Uyên. Cả hai máy nhìn cùng tên; số dư và chứng từ giữ nguyên. Không nhập lại vốn đầu kỳ, không lập thêm quỹ chỉ để đổi tên.
5. Trang chủ → Phân tích kinh doanh: chọn Ngày/Tuần/Tháng/Quý/Năm/Tùy chọn (từ ngày đến ngày); bấm các nút chuyển nhanh Tổng quan, Tăng trưởng, Dòng tiền, Thu chi, Mặt hàng, Vốn & nợ. Chạm cột/điểm biểu đồ để xem số tiền và số đơn, vuốt ngang nếu cần. Chỉnh mục tiêu theo tháng ở cuối màn hình. Xem HUONG_DAN_PHAN_TICH_KINH_DOANH.md.

### Các quy ước
- Quỹ Uyên: UID người dùng đã cung cấp (Xz8WDEnRznMrpOGWxUmj6BtrnbI3) / touyen.ubna@gmail.com.
- Quỹ Tuấn: ndtuan.689@gmail.com; khi danh sách hộ đã xác minh đúng hai thành viên và có UID Uyên, thành viên còn lại là Tuấn. Không đoán UID từ phần bị cắt trong ảnh.
- Tên người thu, người chi, người lập/xác nhận giao, tên quỹ nhận/chuyển, nhật ký và CSV công nợ dùng tên thân thiện. Khi cần chuyển khoản giao hàng, chọn Tài khoản Tuấn hoặc Tài khoản Uyên; người thao tác được tự nhận biết. Các luồng phiếu thu nợ/chi khác tiếp tục vào quỹ của tài khoản đang thao tác như bản Spark trước, không thay đổi cách hạch toán. Tên quỹ thủ công khác từ bản cũ giữ nguyên để không gộp tài sản nhầm. 
- Xanh ngọc: doanh thu; xanh lá: lợi nhuận và tiền thu; vàng cam: giá vốn; đỏ cam: chi phí và tiền chi; tím: đơn đã giao. Lợi nhuận âm có cột dưới vạch 0, không ép thành 0.
- Báo cáo chỉ tính chứng từ đã ghi sổ; doanh thu trừ hoàn trả/giảm giá, cộng phụ thu; chi phí tính theo kỳ; tiền vào/ra theo nhật ký chứng từ mới. Chuyển quỹ nội bộ và số dư đầu kỳ không tính doanh thu. Không dựng lại lịch sử tiền trước thời điểm kích hoạt sổ quỹ.
- Spark cần mạng để xác nhận ghi quỹ; hạn mức miễn phí và giới hạn thông báo nền vẫn như trước. Xem HUONG_DAN_BAN_MIEN_PHI.md. Nếu chưa từng Publish Rules Spark, thực hiện bước Firebase trong tài liệu đó một lần. Không dùng Test mode.
