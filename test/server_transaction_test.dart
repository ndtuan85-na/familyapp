import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/server_transaction.dart';
void main(){
  test('Server wire format preserves timestamp seconds/nanos and nested maps',(){
    final t=Timestamp(1700000000,123456000);
    expect(encodeServerValue({'list':[t,serverStamp,null],'n':123}),
      {'list':[{'__familyTimestamp':[1700000000,123456000]},{'__familyNow':true},null],'n':123});
  });
}
