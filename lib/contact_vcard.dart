/// Match Vietnamese local/international numbers without changing displayed data.
String contactPhoneKey(String value) {
  var s=value.replaceAll(RegExp(r'[^0-9]'),'');
  if(s.startsWith('0084') && s.length>=12) {s='0'+s.substring(4);}
  else if(s.startsWith('84') && s.length>=11 && s.length<=12) {s='0'+s.substring(2);}
  return s.length>=7?s:'';
}
String _unescape(String value)=>value.replaceAllMapped(RegExp(r'\\([nN,;\\])'),(m)=>m[1]!.toLowerCase()=='n'?' ':m[1]!).trim();

/// Apple and standard UTF-8 vCard 3/4 exports. No network or persistence.
List<Map<String,String>> parseContactVcards(String source) {
  final rows=<Map<String,String>>[];
  String name='',fallback='';
  final phones=<String>[];
  bool active=false;
  final unfolded=source.replaceAll('\r\n','\n').replaceAll('\r','\n').replaceAll(RegExp(r'\n[ \t]'),'');
  for(final line in unfolded.split('\n')){
    if(line.trim().toUpperCase()=='BEGIN:VCARD'){active=true; name=''; fallback=''; phones.clear();continue;}
    if(!active)continue;
    if(line.trim().toUpperCase()=='END:VCARD'){
      final label=name.isEmpty?fallback:name;
      for(final p in phones.isEmpty?<String>['']:phones){
        if(label.isNotEmpty||p.isNotEmpty) rows.add({'name':label.isEmpty?p:label,'phone':p});
        if(rows.length>=5000)return rows;
      }
      active=false;continue;
    }
    final colon=line.indexOf(':');
    if(colon<1)continue;
    final field=line.substring(0,colon).split(';').first.split('.').last.toUpperCase(), raw=line.substring(colon+1);
    if(field=='FN')name=_unescape(raw);
    if(field=='N'){
      final parts=raw.split(';').map(_unescape).toList();
      fallback=parts.where((p)=>p.isNotEmpty).join(' ');
    }
    if(field=='TEL'){
      final phone=_unescape(raw.replaceFirst(RegExp(r'^tel:',caseSensitive:false),''));
      if(phone.isNotEmpty&&!phones.contains(phone))phones.add(phone);
    }
  }
  return rows;
}
