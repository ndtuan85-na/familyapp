import 'dart:typed_data';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<void> exportSalesCsv(String filename, String content) async {
  final directory = await getTemporaryDirectory();
  final file = File('${directory.path}/$filename');
  await file.writeAsString(content);
  await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'text/csv')], text: 'Báo cáo đơn bán Tâm An'));
}

Future<void> exportPendingXlsx(String filename, Uint8List content) async {
  final directory = await getTemporaryDirectory();
  final file = File('${directory.path}/$filename');
  await file.writeAsBytes(content, flush: true);
  await SharePlus.instance.share(ShareParams(files: [
    XFile(file.path, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
  ], text: 'Danh sách đơn chưa giao Tâm An'));
}

Future<void> exportPriceFile(String filename,Uint8List bytes,String mime)async{
  final directory=await getTemporaryDirectory();
  final file=File('${directory.path}/$filename');
  await file.writeAsBytes(bytes,flush:true);
  await SharePlus.instance.share(ShareParams(files:[XFile(file.path,mimeType:mime)],text:'Bảng giá hải sản Tâm An'));
}
