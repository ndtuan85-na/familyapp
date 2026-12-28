# FamilyApp 9.9.9 Build 999 Spark — kiểm thử
Bản nâng cấp trực tiếp từ FamilyApp_v9.9.9_build999_FINAL_source.zip. Không truy cập hoặc sửa production.

| Kiểm tra | Kết quả |
|---|---|
| Flutter SDK 3.50.4 — release JavaScript | Build web thành công |
| Flutter test | 44/44 đạt |
| Python hợp đồng chức năng | 25/25 đạt |
| Node PWA và danh bạ | 5/5 đạt |
| Kiểm tra PWA bản build | 3/3 đạt |
| SQLite worker/WASM SHA256 | 2/2 đạt |
| Firebase Auth, Firestore emulator qua SDK JS | 14/14 đạt |
| Flutter chạy Chrome + Firebase emulator | PASS — 67 phép kiểm trong chương trình smoke |
| Android APK/iPhone thật | Chưa kiểm thử trên thiết bị |

Emulator chỉ dùng demo-familyapp, tài khoản giả. Đã kiểm thử quyền của hai người, tài khoản ngoài hộ, quỹ, nhật ký bất biến, mục tiêu, chuyển quỹ đồng thời trùng mã, giữ hàng đồng thời, quy tắc tồn kê. Smoke Flutter chạy với chính SDK ứng dụng, gồm nhập hàng, sửa phiếu, chặn bán vượt tồn, chỉnh đơn, xác nhận giao, chống ghi trùng, trả hàng, thu/trả công nợ, lịch sử giá, tự ghi quỹ, chuyển quỹ và mục tiêu. Chrome dùng bản 131 và tài nguyên CanvasKit/Firebase JS SDK 11.9.1 nguyên bản được lưu cục bộ cho vòng test; font Roboto từ CDN bị chặn nhưng không ngăn nghiệp vụ. Không phải kiểm thử giao diện mọi màn hình trên iPhone/Android.

Bản Spark bỏ Cloud Functions runtime, không có đường gọi Functions trong Flutter, pubspec hoặc web push. Cấu hình deploy chỉ Rules. Rules và transaction đã được kiểm thử, nhưng không xác minh mọi công thức đối với một thành viên cố tình giả mạo client; phạm vi dành cho hai tài khoản tin cậy. Push nền khi đóng PWA không còn hỗ trợ; thông báo trong app giữ nguyên.

Flutter có cảnh báo Wasm dependency flutter_timezone; build JS release đạt. Xem HUONG_DAN_BAN_MIEN_PHI.md để triển khai và các giới hạn migration, số dư đầu kỳ, quota.
