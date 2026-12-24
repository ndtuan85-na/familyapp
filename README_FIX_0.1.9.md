# FamilyApp Tâm An v0.1.9 – Quản lý đơn bán và giao hàng chung
Ngày 24/12/2026. Nền nâng cấp: source v0.1.8.
Địa chỉ GitHub Pages giữ nguyên: https://ndtuan85-na.github.io/familyapp/

## Quy trình hàng ngày
- Tạo phiếu bán: chọn khách, mặt hàng, số lượng, giá, hẹn giao, thu tiền/giảm giá nếu có; mở Ghi chú giao hàng nếu cần địa điểm/lưu ý. Không bắt buộc nhập thêm trường.
- Mặc định lưu **Chưa giao**. Bật **Đã bán / đã giao ngay** khi khách đã nhận hoặc bán tại chỗ; có hộp thoại xác nhận. Khi có kết nối đơn được tạo rồi xác nhận xuất kho. Nếu tạo phiếu offline, chỉ lưu phiếu chờ gửi; kiểm tra và xác nhận sau khi đã đồng bộ. Nếu phiếu được tạo nhưng thao tác xác nhận chưa gửi hoặc thiếu tồn, giữ hàng đợi kiểm tra; không tạo lại phiếu.
- Trang chính và Phiếu có mục **Đơn bán & giao hàng**. Mặc định tất cả đơn chưa giao, không giới hạn ngày, để không bỏ sót đơn cũ. Các đơn quá hẹn là tập con của chưa giao.
- Lọc Chưa giao, Đã giao/bán, Quá hẹn, Đã hủy, Tất cả. Tìm theo tên không dấu, số điện thoại hoặc hàng hóa, lọc mọi ngày/hôm nay/khoảng ngày; chọn ngày hẹn, ngày lập hay ngày xác nhận. Để báo cáo đơn đã giao hôm nay, chọn Đã giao/bán, Hôm nay và Ngày xác nhận giao/bán.
- Mở từng đơn xem địa chỉ, ghi chú, mặt hàng, số tiền, người lập, người xác nhận; sao chép SĐT. Chọn Đã bán/giao cho một đơn hoặc đánh dấu nhiều đơn rồi xác nhận. Chỉ hủy phiếu chưa giao; với đơn đã ghi sổ dùng chức năng hoàn hàng.
- Tổng quan hiển thị số đơn chưa giao, quá hẹn và đã giao hôm nay. Hai tài khoản cùng householdId xem cùng danh sách Firestore; dữ liệu được cập nhật qua stream. Người thao tác hiển thị Bạn/Thành viên khác theo UID, chưa có tên riêng.
- Phiếu chưa giao chưa giảm kho, chưa ghi công nợ vào sổ; không tự giữ hàng trong tồn. Cần kiểm tra danh sách chưa giao khi nhận thêm đơn. Xác nhận là giao dịch ghi sổ nguyên tử; giao dịch lặp cùng mã không trừ tồn hoặc ghi công nợ thêm. Đơn thiếu tồn hoặc có thao tác lỗi giữ lại để xử lý. Không sửa trực tiếp số tồn.
- Các đơn từ bản cũ status=confirmed được hiển thị Đã giao/bán vì trước đây đã xác nhận xuất. Đây không phải bằng chứng rằng khách thực nhận trong lịch sử. Không đổi dữ liệu cũ. Lịch hẹn riêng vẫn còn, không thay cho đơn bán.

## Xuất danh sách
Bấm Xuất danh sách CSV sau khi lọc. File chỉ có các đơn đang hiển thị, bao gồm mã đơn, trạng thái, tên người mua, điện thoại, địa chỉ, mặt hàng, ngày lập/hẹn/xác nhận, tiền hàng, giảm giá, thành tiền, đã thu và còn phải thu LÚC LẬP, người lập/xác nhận, ghi chú, thao tác chờ trên máy, nguồn dữ liệu.
- CSV UTF-8 BOM, có thể mở bằng Excel/Numbers. Số điện thoại được thêm dấu nháy đơn để hỗ trợ bảo toàn số 0 đầu; ứng dụng đọc CSV có thể hiển thị dấu này. Trên iPhone kiểm tra Tệp hoặc lựa chọn chia sẻ/tải của trình duyệt.
- Nguồn danh bạ hiện tại ưu tiên hơn bản sao SĐT/địa chỉ tại thời điểm lập; đơn cũ thiếu thông tin và khách đã bị xóa có thể không có SĐT.
- Tổng giá trị đơn lọc là tiền hàng trừ giảm giá, không phải doanh thu hay công nợ hiện tại. Đã thu/còn thu khi lập chỉ là ảnh chụp tại thời điểm lập; thanh toán tiếp theo xem Công nợ & thu trả.
- Khi có cảnh báo dữ liệu đệm hoặc thao tác chờ đồng bộ, không coi báo cáo là đủ dữ liệu hai máy. Đơn tạo offline chưa xuất hiện trong danh sách trên máy chủ, nằm ở Phiếu chờ đồng bộ. Hai vợ chồng nên mở mạng và gửi hết hàng đợi trước khi chốt danh sách giao hàng.

## Bảo toàn dữ liệu & triển khai
- Không đổi project Firebase, householdId, SQLite schema, Firestore Rules, Android toolchain, phiên bản dependency hoặc URL. Chỉ bổ sung metadata cho đơn bán mới và lúc xác nhận mới; giữ status pending/confirmed/cancelled đã dùng trước đây. Không có migration ghi đè dữ liệu. Không xóa cache/reinstall khi còn phiếu chờ.
- Sao lưu repo và đồng bộ hết giao dịch. Giải nén ZIP ghi đè vào thư mục gốc GitHub Desktop (có pubspec.yaml), bao gồm .github, lib, tool, test, web và android. Giữ .git. Commit V 0.1.9, Push origin.
- Chờ cả Build Android and Web và Publish Web to GitHub Pages xanh, kiểm tra app báo v0.1.9. Chạy thêm workflow thủ công Test isolated Firebase and SQLite để kiểm thử 2 tài khoản giả lập, Test PWA SQLite in WebKit để kiểm tra engine WebKit; không dùng dữ liệu kinh doanh thật. Nếu lỗi gửi log chi tiết, không xóa dữ liệu.

## Kiểm thử
Đã chạy trong môi trường sửa code: 16/16 Node.js test nghiệp vụ (kể cả cạnh tranh tồn kho, chống ghi trùng), 2/2 Python SQLite schema/cache/hàng đợi, 3/3 Python PWA contract, 2/2 Node.js PWA update. Kiểm tra cú pháp JS, YAML, file wrapper, so sánh byte-for-byte Store/CloudSync/Rules với bản 0.1.8.
Đã thêm 4 test Dart lọc trạng thái/ngày, tổng tiền/danh bạ, CSV, và mở rộng smoke Firebase giả lập: người thứ hai tạo đơn, người thứ nhất xem và xác nhận, người thứ hai xem trạng thái và xác nhận lại không trừ tồn/công nợ lần nữa. Workflow emulators chỉ trỏ loopback và demo-familyapp.
Chưa chạy được Flutter test, build Web/APK, smoke Firebase thật sự, trình duyệt WebKit/Chromium hoặc iPhone; SDK Flutter/Dart và browser binary không có tại đây. CSV tải trên iPhone chưa được xác nhận thực tế. Không ghi dữ liệu thử vào hệ thống kinh doanh.
