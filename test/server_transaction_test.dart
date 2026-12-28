import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/server_transaction.dart';
void main(){
  test('Reservation milli total, empty legacy and invalid negative holds',(){
    expect(heldMilli({'holds':{'a':1000,'b':500}}),1500);
    expect(heldMilli(null),0);
    expect(()=>heldMilli({'holds':{'a':-1}}),throwsStateError);
  });
  test('Cash values allow negative balance but reject decimals and overflow',(){
    expect(moneyInt(-10000),-10000);
    expect(()=>moneyInt(1.5),throwsStateError);
    expect(()=>moneyInt(9007199254740992),throwsStateError);
  });
  test('Server wire format preserves timestamp seconds/nanos and nested maps',(){
    final t=Timestamp(1700000000,123456000);
    expect(encodeServerValue({'list':[t,serverStamp,null],'n':123}),
      {'list':[{'__familyTimestamp':[1700000000,123456000]},{'__familyNow':true},null],'n':123});
  });
}
