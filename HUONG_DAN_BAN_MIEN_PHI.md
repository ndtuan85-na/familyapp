# FamilyApp 9.9.9 Build 999 — Spark (miễn phí)
Internal revision 20261228-spark-analytics. Giữ nguyên Version 9.9.9 Build 999. Thay thế bản SPARK FREE trước đó.
Chỉ dùng Firebase Authentication (email/password), Firestore Spark, GitHub Pages và SQLite trên máy. Không gọi hoặc triển khai Cloud Functions, không dùng Cloud Storage. Không cần bật Blaze/thẻ thanh toán.

## Xử lý hai lỗi trong ảnh
- firebase_functions/internal: bản trước gọi các hàm máy chủ chưa triển khai/không khả dụng. Bản Spark không gọi chúng.
- cloud_firestore/permission-denied: quy tắc cũ không cấp phép các bảng mới. Cần cập nhật firestore.rules **một lần nếu chưa dùng bản Spark**. Nếu bản SPARK FREE đã chạy được sổ quỹ và mục tiêu, Rules ở bản này giống hệt, không cần Publish lại. Không chuyển sang Test mode, không mở toàn bộ database.

## Triển khai an toàn, một lần
1. Đóng app trên cả hai điện thoại sau khi đã đồng bộ các phiếu chờ (phiếu bị lỗi nên giữ nguyên trên máy). Sao lưu JSON của ứng dụng. Không xóa dữ liệu thật, không đổi tài khoản, không tạo project mới. 
2. Mở Firebase Console https://console.firebase.google.com/ → chọn dự án hiện tại seafood-38304 (xác nhận trùng lib/firebase_options.dart).
3. Kiểm tra gói Spark. Nếu đang Spark, giữ nguyên. Nếu đã bật Blaze trước đây, kiểm tra các dịch vụ đang chạy và chi phí rồi tự quyết định hạ gói; bản này không yêu cầu Blaze. Không nhập thẻ.
4. **Bỏ qua bước này nếu đã Publish Rules bản SPARK FREE trước đó.** Nếu chưa, vào Firestore Database → Rules. Mở tệp firestore.rules trong ZIP bằng Notepad/VS Code, copy **toàn bộ** nội dung, dán đè Rules hiện tại, bấm Publish. Không tự tạo thêm collection hoặc sửa members. Hai tài khoản cũ giữ nguyên.
   Phương án dùng CLI nếu đã cài và đăng nhập: `firebase deploy --only firestore:rules --project seafood-38304`. Chỉ chọn một trong hai cách. Không chạy deploy functions.
5. Giải nén ZIP, chép đè toàn bộ mã nguồn vào repo FamilyApp; lưu ý thư mục ẩn .github và firebase.json. Không xóa .git. Commit/Push main qua GitHub Desktop một lần. Chờ Actions xanh; GitHub Pages sẽ cập nhật.
6. Hai điện thoại mở lại app, chấp nhận cập nhật/refresh. Nếu có phiên đang mở, đóng rồi mở lại. Kiểm tra quỹ và mục tiêu. Không xóa cache nếu còn phiếu chưa đồng bộ.
7. Mở Sổ quỹ: mỗi tài khoản có quỹ tự tạo, số dư được tự ghi theo chứng từ mới. Tên hiển thị tự đồng bộ thành Quỹ Tuấn và Quỹ Uyên. Không đổi UID, ID quỹ, số dư, lịch sử giao dịch hay tài khoản đăng nhập. Hai vợ chồng đối chiếu số dư thực và chỉ bổ sung đầu kỳ nếu chưa thực hiện trước đó. Lịch sử trước bản này không tự cộng lại để tránh trùng. Máy thứ hai mở Sổ quỹ lần đầu để cập nhật tên email của mình.
8. Trên app, đặt mục tiêu tháng; kiểm tra đồng bộ hai máy. Nếu đã có dữ liệu cũ, lần đầu sẽ tự xây dựng tồn kê trong transaction. Không sửa tồn thực. Nếu có đơn legacy processing hoặc trên 449 thay đổi, app dừng migration an toàn và cần đối chiếu.

## Phạm vi miễn phí và giới hạn
- Spark có hạn mức miễn phí Firestore 1 GiB lưu trữ, 50.000 lượt đọc/ngày, 20.000 lượt ghi/ngày, 20.000 lượt xóa/ngày; hạn mức có thể thay đổi theo Firebase. Vượt quota Spark: dịch vụ có thể bị tạm chặn đến chu kỳ tiếp theo, không tự kích hoạt thanh toán. Xem https://firebase.google.com/docs/firestore/pricing.
- Không có push nền từ máy chủ khi app đã đóng. Thông báo trong ứng dụng, dấu số tin mới và đồng bộ realtime vẫn hoạt động khi có mạng và app đang mở. Không có máy chủ hẹn giờ chạy nền. Lịch nhắc chạy khi ứng dụng hoạt động.
- Giao dịch tồn, quỹ, chứng từ, giá và công nợ được commit nguyên tử qua Firestore transaction, đọc dữ liệu mới, xử lý đồng thời. Rules hạn chế truy cập ra ngoài hộ, yêu cầu marker ghi cùng transaction, khóa sửa nhật ký/quỹ lịch sử, kiểm tra chỉ tiêu tồn không âm và phần giữ khai báo.
- Khác bản Functions: thuật toán nghiệp vụ nằm trên ứng dụng, Rules không thể kiểm chứng toàn bộ phép cộng động giữ hàng hoặc chống gian lận của một người đã có quyền hộ và cố ý tự sửa request. Dùng cho hai tài khoản đáng tin cậy. Không cấp quyền ngoài. Không dùng bản app cũ sau khi Publish Rules.
- Nếu mất mạng, dữ liệu đệm/phiếu chờ đồng bộ vẫn hoạt động như trước; không coi phiếu chờ là đã giữ hàng. Sổ quỹ và chuyển quỹ cần mạng để xác nhận. 
- Không triển khai vào dữ liệu thật trong quá trình phát triển. Chỉ dùng project demo-familyapp khi test. Tệp functions/ còn lưu làm tham chiếu lịch sử; không phải thành phần vận hành Spark, firebase.json không cấu hình Functions. Nếu đã triển khai Functions ở bản trước, app mới không dùng chúng; kiểm tra/quản lý các dịch vụ cũ trong Console nếu muốn ngừng phát sinh chi phí.

## Kiểm thử
Đọc KIEM_THU_SPARK.md. Workflow Test isolated Firebase and SQLite chỉ chạy Auth/Firestore emulator.
