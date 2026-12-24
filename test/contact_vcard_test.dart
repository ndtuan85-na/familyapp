import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/contact_vcard.dart';
void main(){
  test('Apple vCard export, folded name and multiple numbers',(){
    final records=parseContactVcards('BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Nguyễn Văn\r\n A\r\nitem1.TEL;TYPE=CELL:+84 912 345 678\r\nTEL;TYPE=HOME:0912345679\r\nEND:VCARD\r\nBEGIN:VCARD\nN:Trần;B;;;\nTEL:tel:0901234567\nEND:VCARD');
    expect(records.length,2);
    expect(records.first,{'name':'Nguyễn VănA','phone':'+84 912 345 678 / 0912345679'});
    expect(records.last,{'name':'Trần B','phone':'0901234567'});
  });
  test('Vietnam phone number matching',(){
    expect(contactPhoneKey('+84 912 345 678'),contactPhoneKey('0912-345-678'));
    expect(contactPhoneKey('0084912345678'),contactPhoneKey('0912345678'));
    expect(contactPhoneKey(''),isEmpty);
    expect(contactsSharePhone('0901234567 / +84 912 345 678','0912345678'),isTrue);
    expect(contactsSharePhone('0912345678','0987654321'),isFalse);
  });
  test('ignore malformed and incomplete cards',()=>expect(parseContactVcards('FN:abc\nBEGIN:VCARD\nFN:unfinished'),isEmpty));
}
