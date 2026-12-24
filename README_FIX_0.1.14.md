# FamilyApp v0.1.14 – công nợ đối tác (+15)

Dựa trên đầy đủ source v0.1.13; không thay đổi link GitHub Pages, quy tắc tồn kho, quy trình nhập/bán, Firebase rules hoặc schema SQLite.

## Sổ công nợ
- Vào Công nợ & thu trả, chọn Phải thu khách/Phải trả NCC. Mặc định chỉ hiện đối tác còn nợ, sắp xếp theo số dư giảm dần; tìm tên không dấu hoặc SĐT, chọn Tất cả để xem lịch sử khách đã thanh toán hết.
- Bấm một đối tác: tổng dư nợ đã ghi sổ, các phiếu còn nợ, lịch sử giao dịch, đối soát theo 7/30 ngày hoặc khoảng ngày tự chọn, xuất CSV UTF-8 có BOM.
- Công thức: nợ đầu kỳ + tiền hàng phát sinh - tiền thanh toán - phần giảm nợ do trả hàng = nợ cuối kỳ. Tiền hoàn lại do trả hàng được hiển thị riêng; không trừ hai lần. Chỉ chứng từ posted, không cộng đơn bán chưa giao/hủy.
- Báo cáo dùng ngày ghi sổ (createdAt), không phải ngày hẹn giao/ngày tiền thực nhận nếu ghi offline muộn. Chỉnh sửa phiếu nhập làm báo cáo lịch sử phản ánh số liệu đã chỉnh; chưa phải báo cáo chốt kỳ bất biến. Cảnh báo khi nợ theo sổ hoặc dư nợ từng phiếu không khớp số dư máy chủ; không tự sửa dữ liệu.
- Các tổng tiền hàng/đã thanh toán được chuyển từ danh sách chung sang sổ chi tiết theo kỳ của từng đối tác.

## Thanh toán theo tổng nợ, không theo đơn
- Chọn khách/NCC → Thu tiền khách/Trả tiền NCC → nhập số tiền thực thanh toán (một phần hoặc hết nợ), hình thức và ghi chú tùy ý → xác nhận.
- Tự phân bổ cho phiếu còn nợ cũ nhất theo ngày ghi sổ, không phải tìm/chọn từng đơn. Mỗi lần thanh toán có mã PT/PC riêng, ghi lịch sử và dư nợ trước/sau. Không ghi lại doanh thu/giá vốn/chi phí hay thay đổi tồn kho.
- Giao dịch Firestore kiểm tra số dư và từng phiếu, số tiền dương không vượt nợ, mã thao tác ổn định khi ghi lại. Chưa hỗ trợ ứng trước/trả vượt nợ; nếu hơn 100 phiếu cần chia đợt. Mã ổn định chống retry cùng giao dịch, không thể phát hiện tuyệt đối hai người cùng nhập hai mã khác nhau cho một khoản tiền thật.
- Nếu offline, khoản thu/trả chờ gửi trên thiết bị, chưa giảm số dư máy chủ. Không lập lại. Nếu bị từ chối do vượt nợ hoặc giới hạn phân bổ, hàng đợi dừng để người dùng đối soát; không tự áp tiền vào nợ mới. Vào Phiếu chờ đồng bộ, thử lại sau xác minh hoặc bỏ yêu cầu nếu nhập nhầm/đã ghi đúng ở phiếu khác, có kiểm tra máy chủ chưa ghi phiếu trước khi bỏ. Không xóa giao dịch thật. Chức năng trả hàng vẫn ở sổ phiếu.
- Không đổi dữ liệu lịch sử hoặc chuyển số dư tự động.

## Kiểm thử và cập nhật
Python static contracts (PWA, SQLite, luồng phiếu và công nợ), Node mock (chọn danh bạ và cập nhật PWA) chạy cục bộ. Bổ sung Dart test tính toán nợ, CSV; bổ sung Firebase emulator test thanh toán nhiều phiếu, chống ghi lặp, vượt nợ và thanh toán NCC. Chưa chạy Flutter/Dart (SDK không có trong môi trường), chưa build web/APK, chưa chạy emulator hoặc iPhone thực tế. Không thử dữ liệu trên Firebase kinh doanh.
Giải nén toàn bộ vào thư mục GitHub Desktop (giữ nguyên .git), commit V 0.1.14, Push origin, chờ Actions xanh rồi mở lại PWA.
