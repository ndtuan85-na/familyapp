import 'dart:typed_data';
Future<void> exportSalesCsv(String filename, String content) async {
  throw UnsupportedError('Thiết bị chưa hỗ trợ xuất file.');
}

Future<void> exportPendingXlsx(String filename, Uint8List content) async {
  throw UnsupportedError('Thiết bị chưa hỗ trợ xuất file Excel.');
}

Future<void> exportPriceFile(String filename,Uint8List bytes,String mime)async{
  throw UnsupportedError('Thiết bị chưa hỗ trợ xuất bảng giá.');
}
