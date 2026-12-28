# Tâm An / FamilyApp — bản bàn giao 9.9.9 (Build 999)
Internal web revision: 20261228-final. Nâng cấp trực tiếp từ mã nguồn R3.
Đây là hướng dẫn chính. README phiên bản cũ chỉ dùng đối chiếu lịch sử.

## 1. Nghiệp vụ

- Sổ quỹ tự động theo Firebase Auth UID. Hai quỹ cá nhân được tạo khi mở Sổ quỹ hoặc khi phát sinh tiền. Ứng trước đơn bán được cộng khi lưu, nhận thêm lúc giao chỉ cộng phần thêm. Nếu chuyển khoản vào tài khoản người còn lại, người thu vẫn được ghi riêng và quỹ nhận được cộng đúng. Nhập hàng, sửa tiền nhập, thu/trả nợ, hoàn khách, NCC hoàn tiền, chi phí thực trả được liên kết với chứng từ trong cùng transaction.
- Sửa số tiền ứng trước / đã trả chỉ khi có khoản chênh lệch thực tế; chênh lệch vào quỹ người sửa. Khi hủy đơn có ứng trước, hoàn tiền khách trước khi bấm Hủy; ứng dụng ghi chi quỹ người hủy. Giao không thu thì chỉ xác nhận giao; số còn lại thành công nợ. Yêu cầu giao trùng có nội dung thu khác nhau bị báo xung đột để đối soát.
- Chuyển quỹ: chọn quỹ nguồn của mình, quỹ đích, số tiền, lý do. Server kiểm số dư, đổi hai số dư và tạo nhật ký nguyên tử. Cùng mã + nội dung trả kết quả cũ; đổi nội dung cùng mã bị từ chối. Mã chưa rõ kết quả được giữ tại trình duyệt để thử lại. Chuyển quỹ không tăng doanh thu.
- Lịch sử giá: giá nhập cuối, giá bán lẻ/sỉ, cấu hình sỉ, ngưỡng lượng và giá theo ngưỡng. Lưu trước/sau, người ghi, thời điểm máy chủ, mã chứng từ nhập/sửa hoặc danh mục. Giá đã chốt của đơn cũ không đổi khi đổi danh mục.
- Tồn kê = tồn thực - giữ hàng theo từng đơn chờ, tính milli đơn vị chuẩn. Server kiểm tổng theo từng mặt hàng, quy đổi, số giữ, lượng và giá trị tồn khớp chứng từ. Tạo/sửa đơn giữ đúng lượng; giao trừ tồn thực và nhả đúng phần giữ; hủy chỉ nhả giữ. Sửa phiếu nhập, trả NCC không làm thiếu tồn kê. Rules không cho client ghi trực tiếp stock/orders/documents/balances/cashFunds/cashJournal/priceHistory; callable ghi sổ cũ bị khóa. Local queue vẫn lưu offline nhưng chưa đồng bộ chưa phải đơn được máy chủ giữ hàng.
- Migration tồn kê: tự tạo lại holds từ đơn đang chờ khi đăng nhập trực tuyến hoặc ghi nghiệp vụ lần đầu. Callable migrateReservations có preview=true (không ghi), marker chống lặp. Không đổi tồn thực, không tự hủy đơn. Nếu số giữ cũ vượt tồn, tồn kê âm cho thấy thiếu; hủy đơn chưa giao hoặc nhập thêm hàng. Không đặt thêm làm thiếu hơn. Nếu thấy đơn legacy ở trạng thái processing, migration dừng an toàn; phải đối chiếu chứng từ đã ghi trước khi quản trị viên xử lý. Giới hạn migration trực tuyến 449 bản ghi thay đổi một transaction; hộ lớn hơn cần migration bảo trì theo lô.
- Mục tiêu: doanh thu, lợi nhuận tạm tính, số đơn giao theo tháng; phần trăm hoàn thành, xem 3/6/12 tháng. Doanh thu ròng sau giảm giá và hoàn trả; lợi nhuận = doanh thu ròng - giá vốn - chi phí ghi nhận + điều chỉnh trả NCC. Số đơn đếm chứng từ bán đã ghi sổ, kể cả đơn trả hàng sau đó. Dòng tiền lấy từ nhật ký quỹ mới, không trộn với doanh thu.
- Đối chiếu: Sổ quỹ có kỳ từ ngày đến ngày, lọc từng quỹ, tổng thu vào/chi ra và dòng chứng từ. Lịch sử giá tìm tên/mã, cùng kỳ. Backup JSON có quỹ, nhật ký, lịch sử giá, mục tiêu, dữ liệu legacy và timestamp lồng nhau.

### Số dư đầu kỳ — quan trọng
Không tự cộng lại các khoản thu/chi R3 và cũ: R3 có ghi quỹ thủ công, không đủ căn cứ khoản nào đã ghi hoặc thuộc ai. Quỹ thủ công cũ giữ nguyên. Quỹ tự động bắt đầu 0 hoặc số dư giao dịch mới. Hai vợ chồng đối chiếu tiền thực giữ ở thời điểm nâng cấp, nhập Bổ sung vốn / số dư đầu kỳ hoặc chuyển từ quỹ thủ công cũ sang quỹ mới đúng một lần. Không ghi lại tiền đã có trong chứng từ mới. Quỹ có thể âm khi thực chi, phản ánh đã ứng vốn; chuyển quỹ chỉ được phép khi nguồn đủ số dư.
Quỹ theo người gồm cả tiền mặt và chuyển khoản, không phải tích hợp số dư ngân hàng. Hình thức thanh toán được lưu khi chứng từ cung cấp. Không suy diễn lịch sử giá trước bản này. Chỉ ghi Chi phí khi đã thực chi; phí trong phiếu nhập không ghi thêm lần hai.

## 2. Triển khai một lần — người quản trị thực hiện
CHƯA triển khai Firebase production hay sửa dữ liệu thật trong quá trình thực hiện bản này. Không chạy các lệnh production trong môi trường test.

1. Hai điện thoại kết nối mạng, đồng bộ hết hàng đợi R3. Sao lưu JSON từ ứng dụng; tốt nhất thêm export Firestore quản trị viên. Giữ ZIP R3/Git tag để đối chiếu. Đóng app cả hai máy lúc nâng cấp.
2. Giải nén ZIP vào thư mục tạm; dùng GitHub Desktop chép đè các file source vào repo FamilyApp (kể cả thư mục ẩn .github, functions, firestore.rules, firebase.json). Không xóa .git, cấu hình cá nhân, Firebase secrets hay dữ liệu trình duyệt. Chưa push ngay.
3. Cài/use Firebase CLI với tài khoản có quyền project; Node.js 22, Java 21 nếu chạy emulator. Kiểm tra project trên Firebase Console và CLI; cấu hình web hiện tại trỏ seafood-38304. Không tự tạo project hay đổi email hai người. Nếu project thực tế khác, dừng và chỉnh cấu hình trước.
4. Từ thư mục repo, mở PowerShell. Lệnh sau chỉ chạy một lần, sau khi xác nhận backup và đúng project. Functions cần Blaze/quyền triển khai; giữ VAPID secrets đã có để push hoạt động.

        npm ci --prefix functions
        firebase login
        firebase projects:list
        firebase deploy --only functions,firestore:rules --project seafood-38304

   Phải triển khai cả Functions và Rules, không chỉ GitHub Pages. Đường ghi cũ bị khóa; không tiếp tục dùng R3.
5. GitHub Desktop commit toàn bộ source, push main một lần. GitHub Actions dùng Flutter 3.50.4; Publish Web to GitHub Pages build, upload artifact rồi deploy tên github-pages. Nếu Actions xanh không cần build tay. Repo khác đường dẫn /familyapp/ phải chỉnh base-href.
6. Khi Pages xanh, cả hai máy mở app, bấm cập nhật/nạp lại khi có báo. Đăng nhập hai email cũ. Kiểm tra Version 9.9.9 Build 999. Không xóa cache/IndexedDB nếu còn phiếu offline. Mở Kho xem tồn kê, mở Sổ quỹ đối chiếu số dư đầu kỳ. Kiểm tra nghiệp vụ nhỏ thực tế có đối chiếu; không tạo dữ liệu giả trên production nếu không cần.
7. Rollback phải rollback web VÀ backend/rules tương thích sau khi sao lưu, đối chiếu giao dịch mới; không đổi riêng UI về R3, không khôi phục snapshot đè dữ liệu mới.

## 3. Kiểm thử / bảo trì — chỉ dự án demo

    npm ci --prefix functions
    npm test --prefix functions
    flutter pub get
    flutter test
    bash tool/prepare_sqlite_web.sh
    flutter build web --release --pwa-strategy=none --base-href /familyapp/
    python3 tool/pwa_contract_test.py build/web

Emulator (không dùng project thật):

    firebase emulators:exec --project demo-familyapp --config firebase.emulator.json --only auth,firestore,functions "node tool/final_emulator_test.cjs"

Workflow Test isolated Firebase and SQLite có kiểm thử trình duyệt Flutter rộng hơn. Nếu môi trường hạn chế Unix socket, chạy kiểm thử handler với Auth/Firestore emulator:

    FAMILY_DIRECT_HANDLERS=1 firebase emulators:exec --project demo-familyapp --config firebase.emulator.json --only auth,firestore "node tool/final_emulator_test.cjs"

Không dùng local_functions_bridge.cjs ngoài localhost/demo. Nó là adapter kiểm thử, không triển khai. SQLite worker/WASM tương thích SQLite 2.9.4 được kèm theo với kiểm hash tool/sqlite-assets.sha256; CI tái tạo nếu thiếu hoặc yêu cầu.
Kiến trúc: Flutter tính đề xuất nghiệp vụ và đọc snapshot; máy chủ so lại snapshot trong Firestore transaction, kiểm quy tắc kho/giá vốn/công nợ và tự tạo nhật ký quỹ/giá. Không phải toàn bộ thuật toán Flutter được viết lại thành API riêng; không coi đây là hệ thống kế toán đã kiểm toán hoặc cơ chế chống gian lận của người có quyền hộ. Báo cáo lợi nhuận là tạm tính.
