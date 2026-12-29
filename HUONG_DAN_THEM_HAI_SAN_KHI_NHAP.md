# FamilyApp 9.9.9 Build 999 — thêm nhanh hải sản từ phiếu nhập

1. Trang chủ → Nhập hàng → Tìm và chọn hải sản.
2. Gõ tên cần nhập. Nếu chưa có, bấm **Thêm hải sản mới** (nút có sẵn cả khi danh mục trống).
3. Tên vừa tìm được điền sẵn. Kiểm tra tên, nhóm (mặc định Hải sản), đơn vị chuẩn (mặc định kg; đổi thành lít, con, hộp... trước khi lưu).
4. Bấm **Lưu và chọn**. Mặt hàng được lưu danh mục chung và tự chọn vào dòng đang lập. Nhập số lượng, giá nhập, giá bán lẻ/sỉ như trước; giữ nguyên nhà cung cấp, các dòng khác, phí, thanh toán.
5. Lưu phiếu nhập như bình thường. Việc thêm danh mục không tự tạo phiếu hay ghi kho/công nợ/quỹ. Nếu hủy phiếu nhập sau khi tạo mặt hàng, danh mục đã tạo vẫn còn (có thể dùng lần sau).

Thêm nhanh chỉ áp dụng nhập hàng mới, không thay luồng bán hàng (chỉ bán mặt hàng đã nhập, còn tồn kê). Cần mạng để xác nhận danh mục mới; nếu không lưu được, hộp nhập giữ thông tin và cho thử lại. Tên giống nhau sau chuẩn hóa chữ hoa/thường và khoảng trắng được kiểm tra trên server trong transaction hiện có; không tự sửa giá, nhóm, đơn vị hoặc ghi đè danh mục cũ. Nếu tên đã có với đơn vị khác, cần chọn đúng loại hoặc đặt tên phân biệt. Giữ dấu tiếng Việt để tránh gộp nhầm mặt hàng khác nhau. Kiểm soát trùng áp dụng luồng thêm nhanh; không tự gộp dữ liệu cũ.

Giữ Version 9.9.9 Build 999, revision 20261229-spark-quick-product. Không thêm Cloud Functions, thư viện, collection hoặc Firebase Rules mới. Cần mạng khi tạo danh mục; không sửa dữ liệu production trong phát triển. Cập nhật bằng giải nén/ghi đè source, commit/push, chờ Actions build.
Kiểm thử lần này: 27/27 hợp đồng Python, 5/5 Node đạt. Thêm 4 test Flutter (logic tên, giao diện 320/390px, lưu lỗi và thử lại) và 5 phép kiểm emulator mới cho tạo danh mục, không ghi kho, dùng tên trùng, từ chối đơn vị sai và tài khoản thứ hai. Môi trường không có Flutter/Dart SDK nên chưa chạy test mới/build thực tế. Các kết quả Flutter cũ không phải kết quả kiểm thử bản này.
