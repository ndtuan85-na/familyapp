# Tâm An 9.9.9 Build 999 — Tìm và thêm hải sản đặt trước
Nền bản SPARK_DELIVERY_GROUPS. Revision 20261230-spark-preorder-search.

## Cách sử dụng
1. Đặt hàng trước → Thêm đặt trước → Thêm hải sản.
2. Màn hình Chọn hải sản có một ô tìm kiếm và danh sách kết quả trực tiếp. Gõ tên có dấu hoặc không dấu (ví dụ "muc ong", "cá thu"). Không cần mở dropdown hay bấm Enter. Chạm đúng mặt hàng để nhập số lượng và ghi chú riêng.
3. Nếu chưa có, chọn Thêm hải sản mới ngay trên màn hình tìm kiếm. Tên đang gõ được điền sẵn, sửa lại dấu tiếng Việt nếu cần. Nhập nhóm và đơn vị chuẩn, bấm Lưu và chọn. Nếu tên/đơn vị đã tồn tại tương ứng, dùng lại mã danh mục; nếu trùng nhiều hoặc khác đơn vị, báo rõ để chọn đúng. Cần mạng và đúng phiên đăng nhập. Danh mục mới được lưu dùng chung cho hai người và giữ trong bản nháp hiện tại.
4. Nhập số lượng (ví dụ 0,5), ghi chú, bấm Lưu mặt hàng. Chạm dòng đã thêm để sửa; bấm tên mặt hàng để tìm lại, vẫn giữ số lượng/ghi chú đã nhập. Lưu phiếu đặt trước như cũ.
5. Tạo danh mục là thao tác độc lập: nếu hủy dòng/phiếu sau khi đã tạo danh mục, mặt hàng vẫn tồn tại trong danh mục. Không tự sinh hàng tồn, giá, doanh thu, công nợ hoặc quỹ. Chỉ khi nhập hàng/chốt bán mới áp dụng kiểm soát và giá theo nghiệp vụ cũ.

## Triển khai
Sao lưu, thay source trên GitHub như bản trước, commit/push và chờ cả workflow thành công. Nếu đã cập nhật Rules hỗ trợ đặt trước từ bản SPARK_PREORDERS thì không cần Publish Rules lần này; Rules, Firebase config, nghiệp vụ API kho/quỹ/công nợ và nhóm khách giữ nguyên. Không bật Blaze hoặc Functions. Mở lại app; PWA revision mới dù Version/Build giữ nguyên. Không xóa dữ liệu chưa đồng bộ.

## Kiểm thử
- Dart analyzer: 0 error, còn warning/info (300 vấn đề tổng cộng).
- 42 kiểm tra hợp đồng Python (39 cũ + 3 mới), 5 Node kiểm tra PWA và danh bạ: đạt.
- Dart smoke đặt trước, nhóm giao hàng và Excel theo nhóm: đạt.
- Bổ sung 3 widget test tìm có/không dấu, không có kết quả, đổi mặt hàng giữ bản nháp, tạo mới tự chọn ở màn hình 320/390 px và màn hình mặc định; để workflow chạy.
- Chưa chạy được flutter test, Web/APK build và thử iPhone thật trong môi trường này; không tự triển khai Firebase production.
