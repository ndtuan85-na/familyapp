# Tâm An FamilyApp — đặt hàng trước và phân nhóm khách hàng
**Version 9.9.9 · Build 999 · revision 20261230-spark-preorders**

Bản này phát triển từ FamilyApp_v9.9.9_build999_SPARK_BUILD_FIX_source.zip ngày 29/12/2026.
Giữ nguyên sáu tab, bảng giá, quỹ Tuấn/Uyên, công nợ, kho và quy trình giao hàng.
Không dùng Cloud Functions hoặc nâng lên Blaze; tiếp tục Firebase Auth + Firestore Spark, trong hạn mức miễn phí của dự án.

## 1. Cập nhật một lần (không cần tạo Firebase mới)

1. Sao lưu mã nguồn hiện tại và xuất sao lưu dữ liệu JSON từ ứng dụng đang chạy; kiểm tra không còn phiếu chờ đồng bộ. Không xóa database hay hai tài khoản đang dùng.
2. Trên **Firebase Console của đúng dự án hiện tại**, mở Firestore Database → Rules. Sao lưu rules đang dùng, đối chiếu nếu anh từng tự bổ sung rule riêng. Dán toàn bộ nội dung file `firestore.rules` của ZIP này và bấm **Publish**. Việc này thêm collection `preorders` và bảo vệ giao dịch; không xóa dữ liệu cũ, không cần Functions, không cần thẻ thanh toán. Có thể dùng lệnh `firebase deploy --only firestore:rules --project <project-id-thuc-te>` nếu đã cài Firebase CLI; không chạy deploy Functions.
3. Giải nén toàn bộ ZIP, ghi đè vào repo FamilyApp tại máy anh (giữ thư mục .git). Kiểm tra GitHub Desktop Changes, commit và push **một commit mới** lên main. Không re-run commit cũ. Các workflow giữ Flutter 3.50.4.
4. Chờ Publish Web to GitHub Pages và Build Android and Web. Nếu test hoặc build lỗi, mở run mới → menu tải log archive; không bỏ qua kiểm thử.
5. Mở PWA của hai vợ chồng, chọn cập nhật nếu có thông báo. Kiểm tra nhãn 9.9.9 Build 999 và menu Phiếu → Đặt hàng trước. Nếu báo permission-denied ở màn đặt trước, kiểm tra Rules đúng Firebase project và đăng nhập lại. 
6. Trước khi sử dụng chính thức, thử bằng emulator hoặc với các mặt hàng thử nghiệm do anh chủ động tạo; không chuyển đơn thật trong khi kiểm thử.

## 2. Cách sử dụng

- **Danh mục → Khách hàng:** sửa hoặc thêm khách, chọn nhóm gợi ý Khu A, Khu B, Khu xạ trị, Ngoại viện hoặc nhập nhóm riêng. Khách cũ không có nhóm được coi là Chưa phân nhóm, không sửa dữ liệu cũ tự động. Lọc theo nhóm trong danh mục, chọn khách bán hàng, danh sách giao hàng/Excel và đặt trước.
- **Phiếu → Đặt hàng trước → Thêm đặt trước:** chọn khách đã có hoặc nhập tên khách tạm, số điện thoại, nhóm; thêm từng mặt hàng theo đơn vị chuẩn, nhập số lượng (vd 0,5 kg) và ghi chú (làm sạch, cắt khúc, đóng riêng...). Ghi chú chung riêng biệt. Lưu, sửa, hủy phần còn đặt; cần mạng.
- **Gom hàng gửi NCC:** chọn tất cả nhóm để tổng hợp toàn bộ nhu cầu. Mặc định chỉ tính lượng cần nhập = max(0, nhu cầu − tồn có thể bán). Có thể bỏ lọc đó để gửi tổng nhu cầu. Tick mặt hàng dành cho từng nhà cung cấp rồi sao chép gửi Zalo, xuất Excel hoặc PNG. Không xuất tên, điện thoại khách. Ghi chú sơ chế là nhu cầu tổng, không tự phân bổ ghi chú vào phần thiếu. Tồn kho dùng chung giữa nhóm nên không cộng các báo cáo thiếu của nhiều nhóm.
- **Chuyển đơn bán:** sau khi hàng đã nhập, chọn từng đơn, xem giá lẻ/sỉ hiện hành, ngưỡng giá lẻ được tính trên tổng cùng mặt hàng của phiếu. Kiểm tra số lượng, đơn giá, tổng tiền. Nếu thiếu, hiện tên khách, hải sản, cần, tồn thực, đã giữ, còn bán và thiếu. Có thể giảm số lượng chuyển (nhập 0 để bỏ một dòng); phần còn lại vẫn nằm ở Đặt hàng trước.
- **Chốt đơn đủ hàng:** xử lý các đơn đang hiển thị lần lượt theo thời điểm đặt, dùng giá lẻ, không tự chia nhỏ đơn. Xem trước số đơn và giá từng dòng; đơn không đủ hoặc chưa có giá vẫn giữ lại. Mỗi đơn là một giao dịch độc lập. Trong lúc chốt, nếu máy kia thay đổi kho hoặc giá, giao dịch kiểm tra lại và báo lỗi cụ thể; các đơn đã chốt không bị lặp.
- **Đơn bán & giao hàng:** đơn chuyển qua ở trạng thái Chưa giao (hẹn mặc định sau một giờ, có thể sửa hẹn), có ghi chú riêng từng mặt hàng. Khi chốt mới giữ tồn kê, tồn thực chỉ giảm khi giao. Không ghi doanh thu/công nợ/quỹ lúc đặt trước/chốt đơn giá trị thu bằng 0. Chọn giao hàng để ghi sổ và thu tiền như trước.
- **Đơn chưa giao:** lọc theo khu, xem danh sách từng khách, tổng hợp soạn hàng theo ghi chú và xuất Excel. Phiếu bán trực tiếp cũng có trường ghi chú theo dòng.
- Khách tạm chỉ tạo danh mục khách khi lần đầu chuyển thành đơn bán. Nếu khách đã có, nên chọn danh mục cũ để tránh trùng. Không tự gộp khách có tên giống nhau.
- Lịch sử đặt trước: mở công tắc xem đã chốt/hủy; phiếu đã bán chính thức nằm trong Đơn bán & giao hàng.

## 3. Bảo toàn dữ liệu và giới hạn

- Collection mới `preorders` lưu riêng trong hộ gia đình. Đơn bán cũ, kho, quỹ và công nợ không cần migration mới; chu trình migration tồn kê cũ của Spark vẫn nguyên.
- Giao dịch Firestore kiểm tra revision, đọc stock và giá hiện hành, cập nhật giữ hàng, tạo đơn bán và cập nhật nguồn đặt trước cùng lúc. Nếu hai máy cùng chốt, chỉ một giao dịch phù hợp được ghi; mã đơn kết hợp ID đặt trước + revision giúp chống ghi trùng. Rules kiểm tra thành viên, marker, trạng thái, revision và liên kết đơn chuyển đổi.
- Rules Spark không thay thế backend tin cậy chống ứng dụng bị sửa mã cố tình giả mạo mọi trường; vẫn giữ cơ chế giao dịch cùng Firestore Rules của bản Spark. Không thêm dịch vụ trả phí; Spark có hạn mức đọc/ghi, khi vượt hạn mức ứng dụng có thể tạm thời không truy cập.
- Đặt trước dùng đơn vị chuẩn của danh mục. Không đặt giá và không giữ tồn ở giai đoạn đặt trước. Giao dịch chuyển cần kết nối; không đưa vào hàng đợi offline. Có thể sao lưu JSON bao gồm đặt trước.
- Không thực hiện bất kỳ triển khai production, thay đổi database, GitHub hay Firebase thật trong lần phát hành mã nguồn này.

## 4. Kết quả kiểm thử lần này

- Đã tải Flutter SDK 3.50.4 và cache các package đúng lockfile; dùng Dart analyzer với package config cục bộ: 0 lỗi severity error trên toàn dự án. Còn 11 cảnh báo cũ và lint/deprecation/info; không tắt các lint để che lỗi.
- 39/39 kiểm tra Python hợp đồng cũ đạt (SQLite, PWA, tiền tệ, bán hàng, công nợ, nhà cung cấp, bảng giá và navigation).
- 5/5 kiểm tra Node PWA/contact picker đạt.
- 4 tình huống Dart smoke mới đạt: nhóm mặc định/tùy chỉnh, cảnh báo tồn kê theo khách, giá theo ngưỡng và ghi chú, gom thiếu hàng.
- Hai workbook XLSX do Dart thực sự sinh (đơn chưa giao cũ, gom hàng mới) vượt kiểm tra ZIP, XML, số lượng và nội dung.
- Đã thêm 4 bài Flutter test mới và mở rộng test Firebase emulator cho hai tài khoản, giao dịch đồng thời và Rules. Đã kiểm tra cú pháp JS của test emulator, nhưng **chưa chạy thực tế emulator**.
- Lần chạy khởi tạo Flutter offline bị hệ thống an toàn chặn vì có yêu cầu truy cập cloud instance metadata ngoài phạm vi. Vì vậy chưa chạy được toàn bộ Flutter unit/widget test, full web release, APK, emulator của revision này. Không sử dụng dữ liệu hay credential cloud, không né chặn. Workflow CI vẫn bắt buộc chạy test trước build và deploy. Không khẳng định kết quả build thành công khi chưa có chứng cứ.
