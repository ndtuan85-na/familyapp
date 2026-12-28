# Báo cáo kiểm thử — 9.9.9 Build 999 Spark Dashboard
Kiểm thử trên mã bàn giao, không dùng tài khoản hoặc dữ liệu production.

| Hạng mục | Kết quả |
|---|---|
| Flutter tests (gồm 7 phép kiểm mới về tên, số liệu và biểu đồ) | 51/51 đạt |
| Dart analyze lib test | 0 lỗi biên dịch; còn 10 cảnh báo nhỏ từ các phần mã cũ, và thông báo lint |
| Flutter build web release với base href /familyapp/ | Thành công |
| Flutter build target Firebase smoke | Thành công |
| Python hợp đồng tính năng | 25/25 đạt |
| Node PWA/danh bạ | 5/5 đạt |
| PWA bản build | 3/3 đạt |
| SQLite SHA256 | 2/2 đạt |
| Firestore/Auth emulator Rules — thêm phép thử đổi hai tên không đổi tiền | 15/15 đạt |
| Chrome + Firebase emulator, 67 phép kiểm nghiệp vụ | PASS (hai lượt) |
| Dashboard Chrome 390 px, dữ liệu giả | Đã kiểm tra biểu đồ, nhãn, trục và số tiền; dùng font Noto Sans cục bộ trong môi trường test vì CDN font ngoài bị chặn |
| Thiết bị iPhone/Android thật | Chưa kiểm thử trực tiếp |

Kiểm tra biểu đồ ở 320/390/900 px; chọn tháng, thang số có dữ liệu âm, dữ liệu bằng 0, tiền theo kỳ, doanh thu sau hoàn trả, chi phí thuộc kỳ khác, bỏ chứng từ chưa ghi sổ.
Kiểm thử giả lập chứng minh giao dịch đổi tên hai quỹ giữ nguyên số dư, đồng bộ sang tài khoản kia, chuyển quỹ trùng mã chỉ ghi một lần, giữ tồn đồng thời không vượt số dư. Rules và firebase.json giống từng byte với bản SPARK FREE. Không triển khai Firebase thật. Không gọi Cloud Functions. 
Firebase smoke dùng project demo-familyapp với tài khoản giả; kiểm tra nghiệp vụ cũ như nhập/bán, sửa, xác nhận, trả hàng, công nợ, lịch sử giá, sổ quỹ, chuyển quỹ và mục tiêu. Kết quả visual smoke chỉ là kiểm thử Chromium, không bảo đảm mọi thiết bị và cỡ chữ hệ thống.
Web build JavaScript đạt; Wasm dry-run còn cảnh báo flutter_timezone của bản trước. Không có push máy chủ khi ứng dụng đóng, như bản Spark trước.
Tên được ánh xạ theo UID/email đã cung cấp; nếu mở app lần đầu khi mất mạng và chưa đọc được danh sách hộ, một tên tác nhân chưa biết có thể tạm hiện Thành viên khác; khi đồng bộ lại sẽ hiện đúng. Tên/UID/email trong ánh xạ là thông tin nhận diện hiển thị, không phải thông tin xác thực. 
