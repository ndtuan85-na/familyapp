# Kiểm thử — FamilyApp 9.9.9 Build 999 Spark Analytics
Môi trường độc lập, dữ liệu giả, không chạm Firebase production.

| Kiểm thử | Kết quả |
|---|---|
| Flutter unit/widget tests mới và cũ | 59/59 đạt |
| Dart analyze lib/test | Không có lỗi; còn cảnh báo/lint không chặn build |
| Flutter build web release (JavaScript) | Thành công |
| Flutter build Firebase smoke | Thành công |
| Firestore/Auth emulator Rules | 15/15 đạt |
| Chromium + Firebase Emulator, smoke nghiệp vụ | PASS (73 phép kiểm) |
| Hợp đồng Python | 25/25 đạt |
| Node PWA/danh bạ | 5/5 đạt |
| PWA build | 3/3 đạt |
| SQLite SHA256 | 2/2 đạt |
| Biểu đồ ở 320/390/900 px | Kiểm thử widget đạt |
| Giao diện thực tế trong Chromium, dữ liệu demo | Kiểm tra cuộn xuống 6 nhóm, biểu đồ, nhãn và số tiền; font Noto Sans cục bộ do giới hạn CDN môi trường test |
| iPhone/Android thật | Chưa kiểm thử trực tiếp |

Kiểm thử mới bao gồm kỳ ngày/tuần/tháng/quý/năm/tùy chọn, so sánh kỳ tương ứng, giảm giá và trả hàng, số lượng và lãi mặt hàng, chi phí tháng phân bổ, dòng tiền loại trừ chuyển quỹ, tài sản ròng kể cả quỹ âm, biểu đồ đường và vòng. 
Không thêm dịch vụ tính phí. Giữ Firebase Auth + Firestore Spark; Rules/firebase.json giữ nguyên so với SPARK_DASHBOARD. Không triển khai Firebase thật. Build JavaScript thành công; cảnh báo Wasm dry-run phụ thuộc flutter_timezone có sẵn.
Số vốn là ảnh chụp số dư hiện tại; nhật ký quỹ chỉ đầy đủ từ thời điểm ghi sổ, không tự suy đoán người thực hiện hoặc lịch sử thiếu. Lãi từng mặt hàng là lãi gộp. Lợi nhuận chung là tạm tính, không phải báo cáo kế toán pháp định. Không thêm push nền khi đóng ứng dụng.
