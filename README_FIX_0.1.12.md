# FamilyApp v0.1.12 — Nhập kho ngay, sửa phiếu an toàn
Nâng cấp từ v0.1.11. URL giữ nguyên: https://ndtuan85-na.github.io/familyapp/.

## Quy trình
- Nhập hàng: chọn NCC, mặt hàng, số lượng, giá, ngày nhập, phí và số tiền đã trả; bấm Lưu phiếu nhập. Phiếu mới có receiptMode=immediate. Firestore transaction tạo order confirmed, chứng từ posted, cộng tồn/giá trị kho và công nợ, cập nhật giá nhập/bán theo quy tắc cũ. Không có bước duyệt riêng. Nếu offline, giữ giao dịch trong SQLite và chỉ ghi kho khi gửi máy chủ thành công. Mã phiếu ổn định chống ghi hai lần.
- Phiếu nhập: mặc định Tất cả/Mọi ngày. Đã nhập, Phiếu cũ chưa ghi, Đã hủy để lọc. Phiếu cũ pending trên máy chủ và các intent cũ không có receiptMode không tự ghi hàng loạt: chỉ dùng Ghi sổ phiếu cũ cho hàng đã nhận.
- Phiếu đã nhập: mở chi tiết, bấm Sửa phiếu. Cho sửa số lượng, giá nhập, ngày nhập, NCC, chi phí, số tiền đã trả khi nhập. Mặt hàng/đơn vị/hệ số và số dòng giữ nguyên. Không đổi giá bán hiện hành khi sửa giá nhập.
- Sửa cần mạng; kiểm tra từ máy chủ trước khi mở form và lặp lại trong transaction. Kiểm tra revision chống hai người sửa đè nhau. Đảo phần nhập cũ rồi áp dụng phần mới, điều chỉnh nợ nhà cung cấp, cập nhật chứng từ và lưu bản trước sửa vào tài liệu audit. Tài liệu audit không phải chứng từ posted. Không tự sửa/xóa chứng từ bán đã ghi sổ.
- Kho bình quân chưa theo dõi lô; khóa bảo thủ nếu bất kỳ mặt hàng trên phiếu có biến động kho sau lúc ghi/sửa (kể cả một lần nhập khác), đã trả hàng hoặc đã thanh toán công nợ sau lập phiếu. Phiếu không có stockVersions cũng bị khóa. Điều này tránh tính sai giá vốn kể cả khi tồn hiện tại vẫn nhiều. Không tự mở khóa.
- Khi khóa, quay về chi tiết và chọn Trả hàng NCC. Mở đúng chứng từ gốc (không bị giới hạn 100 phiếu gần nhất), chọn dòng và số lượng trả thực tế. Cơ chế cũ kiểm tra tồn hiện có, lượng đã trả không vượt lượng nhập gốc, đối trừ công nợ trước, ghi nhận tiền NCC hoàn nếu vượt nợ. Do chưa theo lô, người dùng phải đảm bảo hàng thực trả đúng thực tế; không dùng trả hàng để giả định sửa doanh thu đã bán. Sai sót khác cần đối chiếu và xử lý chứng từ điều chỉnh phù hợp.
- Bán hàng: chỉ lưu pending, xác nhận giao trong Đơn bán & giao hàng mới ghi sổ. Không đổi API xác nhận bán, báo cáo CSV hay cơ chế đồng bộ.
- Giữ SQLite schema, Firestore Rules, tài khoản và URL. Đồng bộ hết phiếu cũ trước khi nâng cấp; hai máy dùng cùng bản mới.

## Kiểm thử
16 Node, 2 SQLite, 3 PWA contract, 2 PWA update, 9 static workflow tests đạt (32 kiểm tra). YAML và ZIP kiểm tra hợp lệ. Các bài kiểm tra tĩnh không thực thi Dart. Smoke Firebase demo đã sửa kịch bản: nhập ghi kho ngay, lưu lặp, sửa tăng lượng và điều chỉnh nợ, sửa lặp, xác nhận bán bởi tài khoản khác, khóa sửa và trả NCC. Chưa chạy Flutter SDK, build APK/Web, Firebase Emulator hoặc iPhone thật vì không có công cụ tại chỗ. Không ghi dữ liệu thử vào hệ thống kinh doanh.

## Triển khai
Sao lưu, đồng bộ hết phiếu trên hai thiết bị. Giải nén vào gốc repo giữ .git; Commit V 0.1.12, Push origin. Chờ Build Android and Web và Publish Web to GitHub Pages xanh; chạy thủ công Test isolated Firebase and SQLite trước khi sử dụng tính năng mới trên dữ liệu thật. Không xóa storage khi có phiếu chờ.
