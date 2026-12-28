> Bản cũ dùng Functions, chỉ đọc để đối chiếu; bản Spark xem KIEM_THU_SPARK.md.

# Biên bản kiểm thử bản bàn giao 9.9.9+999

Ngày 28/12/2026. Mã nguồn gốc R3, SHA256 `0ea8147ac7ba7a54b197c6f2b075f92a6776517b68bad2025f88a41eedb7657c`.

| Kiểm tra thực tế | Kết quả |
|---|---|
| Flutter 3.50.4, build web release JavaScript | Thành công, exit 0 |
| Flutter test (cũ và mới) | 42/42 đạt |
| Node backend tests (cũ và mới) | 22/22 đạt |
| Node PWA/danh bạ | 5/5 đạt |
| Python kiểm tra cấu trúc/quy trình | 25/25 đạt |
| Python kiểm tra PWA trên bản web build | 3/3 đạt |
| Kiểm tra SHA-256 SQLite worker + WASM | 2/2 đạt |
| Auth + Firestore emulator, gọi trực tiếp handler Functions | 32/32 đạt |
| Build web hai chương trình smoke Firebase/SQLite | Thành công |
| HTTP Functions emulator | Chưa đạt: môi trường từ chối Unix socket, EPERM |
| Browser smoke / Chromium | Chưa chạy được: thiếu Chromium, tải qua Playwright bị HTTP 403 |
| iPhone/Android thực tế, APK, push trên thiết bị | Chưa kiểm thử thực tế |

32 ca tích hợp chạy trên project demo-familyapp với SDK Admin nối vào Firestore emulator và Auth emulator thật; handler callable chạy trực tiếp trong tiến trình test. Kiểm tra migration, đơn legacy, hai tài khoản đặt đồng thời, chống ghi vượt tồn, lặp transaction, quyền truy cập household, giá, quỹ, sửa phiếu nhập, trả hàng, chi phí, mục tiêu và Rules. Không đồng nghĩa với đã kiểm tra giao thức HTTP callable end-to-end. Flutter Web có cảnh báo tương thích Wasm của dependency web, không cản build JavaScript release. Không tuyên bố tất cả luồng UI đã chạy trên trình duyệt hoặc on-device.

Không deploy production, không sửa dữ liệu thật. Xem README_9.9.9_FINAL.md để triển khai và các quyết định về số dư đầu kỳ, migration legacy, hạn mức transaction và mô hình kiểm soát máy chủ. Lệnh kiểm thử được ghi trong README; workflow GitHub Actions cung cấp bước kiểm tiếp HTTP emulator và browser. 
