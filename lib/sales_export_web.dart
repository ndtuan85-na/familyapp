import 'dart:typed_data';
import 'dart:convert';
import 'dart:async';
import 'dart:html' as html;

Future<void> exportSalesCsv(String filename, String content) async {
  final blob = html.Blob([utf8.encode(content)], 'text/csv;charset=utf-8');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)..download = filename;
  html.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  // Give Safari's download handoff time to read the object URL.
  Timer(const Duration(seconds: 30), () => html.Url.revokeObjectUrl(url));
}

Future<void> exportPendingXlsx(String filename, Uint8List content) async {
  final blob = html.Blob([content], 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)..download = filename;
  html.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  Timer(const Duration(seconds: 30), () => html.Url.revokeObjectUrl(url));
}

Future<void> exportPriceFile(String filename,Uint8List bytes,String mime)async{
  final blob=html.Blob([bytes],mime);
  final url=html.Url.createObjectUrlFromBlob(blob);
  final anchor=html.AnchorElement(href:url)..download=filename;
  html.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  Timer(const Duration(seconds:30),()=>html.Url.revokeObjectUrl(url));
}
