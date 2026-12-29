// No production configuration. Only the demo project and loopback emulators.
import 'dart:js_interop';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:seafood_family_app/growth_dashboard.dart';
import 'package:seafood_family_app/business_analytics.dart';
import 'package:seafood_family_app/cloud_sync.dart';
import 'package:seafood_family_app/database_factory.dart';
import 'package:seafood_family_app/store.dart';
import 'package:seafood_family_app/v2_api.dart';
import 'package:seafood_family_app/server_transaction.dart';
import 'package:seafood_family_app/internal_use.dart';

@JS('familyappSmokeReport')
external void report(JSString message);
void check(bool ok, String label) { if (!ok) throw StateError(label); }

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  try {
    if (Uri.base.host != '127.0.0.1') throw StateError('Local emulator only');
    initializeDatabaseFactoryForPlatform();
    await Firebase.initializeApp(options: const FirebaseOptions(
      apiKey: 'fake-api-key', appId: '1:123456789:web:0123456789abcdef',
      messagingSenderId: '123456789', projectId: 'demo-familyapp'));
    await FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9099);
    FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8080);
    final sync = CloudSync.instance;
    sync.ready = true;
    await sync.login('smoke@example.test', 'test-only-password');
    final quick=await FamilyApi.createProductForPurchase(expectedHousehold:sync.householdId!,
      expectedActor:sync.currentUser!.uid,id:'quick_product_smoke',name:'Cá chim kiểm thử',category:'Hải sản',unit:'kg');
    check(quick.created&&quick.id=='quick_product_smoke','Quick purchase catalog created');
    check(!(await FamilyApi.collection('stock').doc(quick.id).get(const GetOptions(source:Source.server))).exists,'Quick catalog does not post stock');
    final repeated=await FamilyApi.createProductForPurchase(expectedHousehold:sync.householdId!,
      expectedActor:sync.currentUser!.uid,id:'quick_product_other',name:'  CÁ CHIM  KIỂM THỬ  ',category:'Không ghi đè',unit:'kg');
    check(!repeated.created&&repeated.id==quick.id&&repeated.data['category']=='Hải sản','Exact duplicate reuses original without overwrite');
    var wrongUnit=false;
    try{await FamilyApi.createProductForPurchase(expectedHousehold:sync.householdId!,
      expectedActor:sync.currentUser!.uid,id:'quick_product_wrong_unit',name:'Cá chim kiểm thử',category:'Hải sản',unit:'con');}
    catch(e){wrongUnit=e.toString().contains('đơn vị');}
    check(wrongUnit,'Duplicate incompatible unit rejected');
    final supplier=await FamilyApi.createSupplierForPurchase(expectedHousehold:sync.householdId!,
      expectedActor:sync.currentUser!.uid,id:'quick_supplier_smoke',name:'NCC kiểm thử nhanh',phone:'0987654321',address:'Test');
    check(supplier['id']=='quick_supplier_smoke','Quick supplier created with stable ID');
    final supplierRetry=await FamilyApi.createSupplierForPurchase(expectedHousehold:sync.householdId!,
      expectedActor:sync.currentUser!.uid,id:'quick_supplier_smoke',name:'NCC kiểm thử nhanh',phone:'0987654321',address:'Test');
    check(supplierRetry['id']==supplier['id'],'Quick supplier retry does not duplicate');
    check(!(await FamilyApi.collection('balances').doc('supplier_quick_supplier_smoke').get(const GetOptions(source:Source.server))).exists,'Quick supplier alone does not create debt');
    var supplierDuplicate=false;
    try{await FamilyApi.createSupplierForPurchase(expectedHousehold:sync.householdId!,
      expectedActor:sync.currentUser!.uid,id:'quick_supplier_duplicate',name:'NCC trùng',phone:'+84987654321',address:'Test');}
    catch(e){supplierDuplicate=e.toString().contains('tương tự');}
    check(supplierDuplicate,'Quick supplier duplicate phone blocked');
    check(!(await FamilyApi.collection('suppliers').doc('quick_supplier_duplicate').get(const GetOptions(source:Source.server))).exists,'Duplicate supplier not created');
    final stock = FamilyApi.collection('stock').doc('p1');
    final balance = FamilyApi.collection('balances');
    final orders = FamilyApi.collection('orders');
    final docs = FamilyApi.collection('documents');
    final purchase = <String, dynamic>{
      'idempotencyKey':'purchase_smoke_001', 'kind':'purchase','receiptMode':'immediate',
      'counterpartyId':'s1','scheduledAt':'2026-01-01T10:00:00Z',
      'paidVnd':300000,'feeVnd':0,'discountVnd':0,
      'lines':[{'productId':'p1','unit':'kg','quantityMilli':4000,
        'factorMilli':1000, 'unitPrice':80000,'salePriceVnd':100000}],
    };
    check(await sync.queueAndSync('createOrder', purchase, id:'purchase_smoke_001'), 'Purchase queue sync: ${sync.lastSyncError}');
    check((await orders.doc('purchase_smoke_001').get()).data()?['status']=='confirmed', 'Purchase posted on save');
    check((await stock.get()).data()?['qtyMilli']==4000, 'Purchase stock immediately');
    check((await balance.doc('supplier_s1').get()).data()?['balanceVnd']==20000, 'Purchase debt immediately');
    await FamilyApi.createOrder(purchase);
    check((await stock.get()).data()?['qtyMilli']==4000, 'Purchase retry not duplicated');
    final editable=await FamilyApi.purchaseForEdit('purchase_smoke_001');
    check((editable['revision']??0)==0,'Initial revision');
    final correction=<String,dynamic>{...purchase,'editId':'test_revision_001','revision':0,'paidVnd':400000,
      'lines':[{'productId':'p1','unit':'kg','quantityMilli':5000,'factorMilli':1000,'unitPrice':80000,'salePriceVnd':100000}]};
    await FamilyApi.editPurchase('purchase_smoke_001',correction);
    await FamilyApi.editPurchase('purchase_smoke_001',correction);
    check((await stock.get()).data()?['qtyMilli']==5000, 'Edit adjusts quantity once');
    check((await stock.get()).data()?['valueVnd']==400000, 'Edit adjusts value once');
    check((await balance.doc('supplier_s1').get()).data()?['balanceVnd']==0, 'Edit adjusts supplier debt');
    check((await orders.doc('purchase_smoke_001').get()).data()?['revision']==1, 'Edit revision once');
    check((await docs.doc('purchase_smoke_001_edit_test_revision_001').get()).exists,'Edit audit exists');
    final firstUid = sync.currentUser!.uid;
    await sync.logout();
    await sync.login('partner@example.test', 'test-only-password');
    final secondUid = sync.currentUser!.uid;
    check(firstUid != secondUid && sync.householdId == 'smoke_household', 'Distinct accounts share the same household');
    check((await FamilyApi.collection('suppliers').doc('quick_supplier_smoke').get(const GetOptions(source:Source.server))).data()?['name']=='NCC kiểm thử nhanh','Second account sees newly created supplier');
    final partnerQuick=await FamilyApi.createProductForPurchase(expectedHousehold:sync.householdId!,
      expectedActor:sync.currentUser!.uid,id:'quick_product_partner',name:'Cá chim kiểm thử',category:'Hải sản',unit:'kg');
    check(!partnerQuick.created&&partnerQuick.id==quick.id,'Second account sees and reuses added product');
    check((await stock.get(const GetOptions(source: Source.server))).data()?['qtyMilli']==5000, 'Partner sees first member purchase');
    check((await orders.doc('purchase_smoke_001').get()).data()?['createdBy']==firstUid, 'Purchase ownership retained');
    final sale = <String,dynamic>{
      'idempotencyKey':'sale_smoke_001','kind':'sale','counterpartyId':'c1',
      'scheduledAt':'2026-01-01T11:00:00Z','paidVnd':100000,'deliveryNote':'Test-only delivery',
      'lines':[{'productId':'p1','unit':'kg','quantityMilli':1000,'factorMilli':1000,'unitPrice':100000},
               {'productId':'p1','unit':'kg','quantityMilli':1000,'factorMilli':1000,'unitPrice':100000}],
    };
    var stockRejected=false;
    try {
      await FamilyApi.createOrder({...sale,'idempotencyKey':'sale_overstock_test','lines':[
        {'productId':'p1','unit':'kg','quantityMilli':3000,'factorMilli':1000,'unitPrice':100000},
        {'productId':'p1','unit':'kg','quantityMilli':3000,'factorMilli':1000,'unitPrice':100000},
      ]});
    } catch(e) {stockRejected=e.toString().contains('SALE_STOCK_LIMIT:');}
    check(stockRejected,'Duplicate lines totaling 6 kg cannot be saved against 5 kg');
    check(!(await orders.doc('sale_overstock_test').get(const GetOptions(source:Source.server))).exists,'Rejected sale not created');
    check((await stock.get(const GetOptions(source:Source.server))).data()?['qtyMilli']==5000,'Rejected sale leaves stock intact');
    check(await sync.queueAndSync('createOrder',sale,id:'sale_smoke_001'), 'Sale queue sync: ${sync.lastSyncError}');
    final pendingSale = (await orders.doc('sale_smoke_001').get(const GetOptions(source: Source.server))).data()!;
    check(pendingSale['status']=='pending' && pendingSale['counterpartyPhone']=='0000000000' && pendingSale['deliveryNote']=='Test-only delivery', 'Pending sale contact snapshot and note');
    check((await stock.get()).data()?['qtyMilli']==5000, 'Pending sale must not change stock');
    check(FamilyApi.availableStock((await stock.get()).data()!)<5000,'Pending sale reserves stock');
    check(!(await docs.doc('sale_smoke_001_posted').get()).exists, 'Save alone does not create a posted sale');
    final beforeDeliveryBalance = await balance.doc('customer_c1').get();
    check(!beforeDeliveryBalance.exists || beforeDeliveryBalance.data()?['balanceVnd']==0, 'Save alone does not add customer debt');
    await sync.logout();
    await sync.login('smoke@example.test', 'test-only-password');
    check((await orders.doc('sale_smoke_001').get(const GetOptions(source: Source.server))).data()?['status']=='pending', 'First account sees partner pending sale');
    // Edit another household member's pending order; nothing posts until delivery.
    final editableSale=await FamilyApi.saleForEdit('sale_smoke_001');
    check(editableSale['order']['status']=='pending','Fresh editable order');
    final changedSale={...sale,'paidVnd':50000,'discountVnd':10000,'deliveryNote':'Revised test-only delivery','lines':[
      {'productId':'p1','unit':'kg','quantityMilli':1500,'factorMilli':1000,'unitPrice':100000}
    ]};
    await FamilyApi.editSale('sale_smoke_001',changedSale,expectedRevision:0,editId:'edit_sale_smoke_001');
    await FamilyApi.editSale('sale_smoke_001',changedSale,expectedRevision:0,editId:'edit_sale_smoke_001');
    final updated=(await orders.doc('sale_smoke_001').get(const GetOptions(source:Source.server))).data()!;
    check(updated['revision']==1&&updated['grossVnd']==150000&&updated['discountVnd']==10000&&updated['paidVnd']==50000&&updated['status']=='pending','Edited once, recalculated amounts');
    check(updated['createdBy']==secondUid&&updated['editedBy']==firstUid,'Creator retained and editor recorded');
    check((await stock.get()).data()?['qtyMilli']==5000&&!(await docs.doc('sale_smoke_001_posted').get()).exists,'Edit changes no stock or posted documents');
    final afterEditBalance=await balance.doc('customer_c1').get();
    check(!afterEditBalance.exists||afterEditBalance.data()?['balanceVnd']==0,'Edit changes no debt');
    var staleEdit=false, staleConfirm=false, staleCancel=false, editStockRejected=false;
    try{await FamilyApi.editSale('sale_smoke_001',sale,expectedRevision:0,editId:'stale_edit_smoke');}catch(_){staleEdit=true;}
    try{await FamilyApi.confirmOrder('sale_smoke_001',expectedRevision:0);}catch(e){staleConfirm=e.toString().contains('SALE_REVISION_CONFLICT:');}
    try{await FamilyApi.cancelOrder('sale_smoke_001',expectedRevision:0);}catch(e){staleCancel=e.toString().contains('SALE_REVISION_CONFLICT:');}
    try{await FamilyApi.editSale('sale_smoke_001',{...sale,'lines':[
      {'productId':'p1','unit':'kg','quantityMilli':3000,'factorMilli':1000,'unitPrice':100000},
      {'productId':'p1','unit':'kg','quantityMilli':3000,'factorMilli':1000,'unitPrice':100000}
    ]},expectedRevision:1,editId:'overstock_edit_smoke');}catch(e){editStockRejected=e.toString().contains('SALE_STOCK_LIMIT:');}
    check(staleEdit&&staleConfirm&&staleCancel&&editStockRejected,'Stale actions and overstock edit blocked');
    await FamilyApi.editSale('sale_smoke_001',sale,expectedRevision:1,editId:'edit_sale_smoke_002');
    check(await sync.queueOrderAction('confirmOrder','sale_smoke_001',expectedRevision:2), 'Confirm edited sale: ${sync.lastSyncError}');
    var deliveredEditDenied=false;
    try{await FamilyApi.editSale('sale_smoke_001',changedSale,expectedRevision:2,editId:'delivered_edit_smoke');}catch(_){deliveredEditDenied=true;}
    check(deliveredEditDenied,'Delivered order locked');
    await FamilyApi.confirmOrder('sale_smoke_001');
    check((await stock.get()).data()?['qtyMilli']==3000, 'Sale quantity once');
    check((await stock.get()).data()?['valueVnd']==240000, 'Sale remaining inventory value');
    check((await balance.doc('customer_c1').get()).data()?['balanceVnd']==100000, 'Customer debt');
    check((await docs.doc('sale_smoke_001_posted').get()).data()?['summary']['cogsVnd']==160000, 'COGS');
    check((await Store.instance.pendingOperations(uid:sync.currentUser!.uid,householdId:sync.householdId)).isEmpty,'Queue empty after ack');
    check((await orders.doc('sale_smoke_001').get()).data()?['createdBy']==secondUid, 'Sale attributed to partner');
    await sync.logout();
    await sync.login('partner@example.test', 'test-only-password');
    final delivered = (await orders.doc('sale_smoke_001').get(const GetOptions(source: Source.server))).data()!;
    check(delivered['status']=='confirmed' && delivered['confirmedBy']==firstUid && delivered['deliveryConfirmed']==true, 'Partner sees delivered status and confirmer');
    await FamilyApi.confirmOrder('sale_smoke_001');
    check((await stock.get(const GetOptions(source: Source.server))).data()?['qtyMilli']==3000, 'Both members can see sale, duplicate confirm cannot double deduct');
    check((await balance.doc('customer_c1').get(const GetOptions(source: Source.server))).data()?['balanceVnd']==100000, 'Duplicate confirm cannot double debt');
    var editDenied=false;
    try { await FamilyApi.editPurchase('purchase_smoke_001',{...correction,'editId':'test_revision_after_sale','revision':1}); }
    on StateError { editDenied=true; }
    check(editDenied,'Purchase locked after sale');
    check((await stock.get()).data()?['qtyMilli']==3000,'Rejected edit leaves stock unchanged');
    await FamilyApi.returnPurchase({'idempotencyKey':'purchase_return_smoke_001','originalId':'purchase_smoke_001_posted',
      'lines':[{'index':0,'quantityMilli':1000,'reason':'Test-only return'}]});
    check((await stock.get()).data()?['qtyMilli']==2000,'Return to supplier reduces available stock');
    check((await docs.doc('purchase_return_smoke_001').get()).data()?['kind']=='purchaseReturn','Separate return document');
    // The same customer has two delivered invoices. One weekly receipt spans both.
    final weeklySale={...sale,'idempotencyKey':'sale_weekly_002','paidVnd':0,'lines':[
      {'productId':'p1','unit':'kg','quantityMilli':1000,'factorMilli':1000,'unitPrice':100000}
    ]};
    await FamilyApi.createOrder(weeklySale);
    await FamilyApi.confirmOrder('sale_weekly_002');
    check((await balance.doc('customer_c1').get()).data()?['balanceVnd']==200000,'Two sale debts aggregate');
    final weeklyReceipt=<String,dynamic>{'idempotencyKey':'weekly_receipt_001','kind':'collect','counterpartyId':'c1','amountVnd':150000,'paymentMethod':'Chuyển khoản'};
    await FamilyApi.recordSettlement(weeklyReceipt);
    await FamilyApi.recordSettlement(weeklyReceipt);
    final receipt=(await docs.doc('weekly_receipt_001').get()).data()!;
    check((receipt['allocations'] as List).length==2&&receipt['previousBalanceVnd']==200000&&receipt['remainingBalanceVnd']==50000,'One receipt allocated over two debts');
    check((await balance.doc('customer_c1').get()).data()?['balanceVnd']==50000,'Duplicate receipt not charged twice');
    check((await docs.doc('sale_smoke_001_posted').get()).data()?['dueVnd']==0,'Old invoice first');
    check((await docs.doc('sale_weekly_002_posted').get()).data()?['dueVnd']==50000,'New invoice remainder');
    var overpaymentDenied=false;
    try{await FamilyApi.recordSettlement({...weeklyReceipt,'idempotencyKey':'weekly_overpayment_001','amountVnd':51000});}catch(e){overpaymentDenied=e.toString().contains('SETTLEMENT_LIMIT:');}
    check(overpaymentDenied,'Overpayment blocked');
    check(!(await docs.doc('weekly_overpayment_001').get()).exists,'Rejected receipt not posted');
    final supplierPurchase={...purchase,'idempotencyKey':'supplier_weekly_001','paidVnd':0,'lines':[
      {'productId':'p1','unit':'kg','quantityMilli':1000,'factorMilli':1000,'unitPrice':80000}
    ]};
    await FamilyApi.createOrder(supplierPurchase);
    final supplierId=purchase['counterpartyId'];
    final supplierBefore=(await balance.doc('supplier_$supplierId').get()).data()!['balanceVnd'] as int;
    final supplierReceipt=<String,dynamic>{'idempotencyKey':'supplier_pay_001','kind':'paySupplier','counterpartyId':supplierId,'amountVnd':50000};
    await FamilyApi.recordSettlement(supplierReceipt);
    await FamilyApi.recordSettlement(supplierReceipt);
    check((await balance.doc('supplier_$supplierId').get()).data()?['balanceVnd']==supplierBefore-50000,'Supplier paid once');
    final customerBefore=(await balance.doc('customer_c1').get()).data()?['balanceVnd'];
    await FamilyApi.master('customers','c1',{'name':'Updated test contact','phone':'0900000001','address':'Test-only'},requireExisting:true);
    check((await FamilyApi.collection('customers').doc('c1').get()).data()?['phone']=='0900000001','Partner information updated in same ID');
    check((await balance.doc('customer_c1').get()).data()?['balanceVnd']==customerBefore,'Contact edit does not affect debt');
    var missingEditDenied=false;
    try{await FamilyApi.master('customers','missing_test_contact',{'name':'Missing'},requireExisting:true);}catch(_){missingEditDenied=true;}
    check(missingEditDenied,'Edit cannot recreate missing customer');
    final discountStockBefore=(await stock.get()).data()!['valueVnd'] as int;
    final discountDebtBefore=(await balance.doc('supplier_s1').get()).data()!['balanceVnd'] as int;
    final discounted={...purchase,'idempotencyKey':'discount_purchase_test','paidVnd':0,'feeVnd':5000,'discountVnd':10000,'lines':[
      {'productId':'p1','unit':'kg','quantityMilli':1000,'factorMilli':1000,'unitPrice':80000}
    ]};
    await FamilyApi.createOrder(discounted);
    check((await stock.get()).data()?['valueVnd']==discountStockBefore+75000,'Purchase discount subtracts from inventory cost');
    check((await balance.doc('supplier_s1').get()).data()?['balanceVnd']==discountDebtBefore+75000,'Purchase discount subtracts from supplier debt');
    await FamilyApi.editPurchase('discount_purchase_test',{...discounted,'editId':'discount_edit','revision':0,'discountVnd':20000});
    check((await stock.get()).data()?['valueVnd']==discountStockBefore+65000,'Edited purchase discount adjusts value');
    check((await balance.doc('supplier_s1').get()).data()?['balanceVnd']==discountDebtBefore+65000,'Edited purchase discount adjusts debt');
    await FamilyApi.returnPurchase({'idempotencyKey':'discount_return_test','originalId':'discount_purchase_test_posted','lines':[{'index':0,'quantityMilli':1000}]});
    check((await balance.doc('supplier_s1').get()).data()?['balanceVnd']==discountDebtBefore,'Return uses discounted original cost');
    await FamilyServer.call('initCashFunds',{});
    final own=FamilyApi.collection('cashFunds').doc('person_$secondUid');
    final partner=FamilyApi.collection('cashFunds').doc('person_$firstUid');
    final ownBefore=(await own.get()).data()!['balance'] as int;
    final partnerBefore=(await partner.get()).data()!['balance'] as int;
    check((await FamilyApi.collection('cashJournal').get()).docs.isNotEmpty,'Automatic cash ledger');
    check((await FamilyApi.collection('priceHistory').get()).docs.isNotEmpty,'Price history created');
    final topup={'id':'test_topup','kind':'in','from':'','to':own.id,'amount':1000000,'note':'Demo'};
    await FamilyServer.call('cashOperation',topup);
    final transfer={'id':'test_transfer','kind':'transfer','from':own.id,'to':partner.id,'amount':10000,'note':'Demo'};
    await FamilyServer.call('cashOperation',transfer);
    await FamilyServer.call('cashOperation',transfer);
    check((await own.get()).data()!['balance']==ownBefore+990000,'Transfer debits once');
    check((await partner.get()).data()!['balance']==partnerBefore+10000,'Transfer credits once');
    await FamilyApi.collection('growthTargets').doc('2026-12').set({'revenue':100000,'profit':20000,'orders':10,'actor':secondUid,'at':FieldValue.serverTimestamp()});
    check((await FamilyApi.collection('growthTargets').doc('2026-12').get()).data()?['orders']==10,'Goal saved');
    var denied = false;
    try {
      await FirebaseFirestore.instance.collection('households').doc('other_household').collection('stock').doc('p1').get(const GetOptions(source: Source.server));
    } on FirebaseException catch (e) { denied = e.code == 'permission-denied'; }
    check(denied, 'Unrelated household access denied');
    final sourceDocs=(await FamilyApi.collection('documents').get()).docs.map((d)=>d.data()).toList();
    final productDocs=(await FamilyApi.collection('products').get()).docs;
    final journal=(await FamilyApi.collection('cashJournal').get()).docs.map((d)=>d.data()).toList();
    final fundDocs=(await FamilyApi.collection('cashFunds').get()).docs.map((d)=>d.data()).toList();
    final stockDocs=(await FamilyApi.collection('stock').get()).docs.map((d)=>d.data()).toList();
    final debtDocs=(await FamilyApi.collection('balances').get()).docs;
    DateTime? stamp(dynamic v)=>v is Timestamp?v.toDate().toLocal():null;
    final period=ReportRange(DateTime(2000),DateTime(2100));
    final performance=businessReport(sourceDocs,period,stamp,catalog:{for(final d in productDocs)d.id:d.data()});
    check(performance.total.orders>=2&&performance.total.customerIds.isNotEmpty,'Dashboard delivered orders and unique customers');
    check(performance.ranked(ProductRank.quantity,unit:'kg').isNotEmpty,'Dashboard quantity ranking uses base unit');
    final cash=cashReport(journal,period,stamp,(v)=>v==firstUid?'Tuấn':v==secondUid?'Uyên':null);
    check(cash.total.net==ownBefore+partnerBefore,'Dashboard cash excludes manual topup and transfer');
    check(cash.byPerson.values.fold<int>(0,(n,p)=>n+p.net)==cash.total.net,'Dashboard actor totals reconcile to cash');
    final capital=CapitalSnapshot.fromRows(fundDocs,stockDocs,{for(final d in debtDocs)d.id:d.data()});
    check(capital.cash==ownBefore+partnerBefore+1000000,'Capital snapshot includes manual topup but transfer nets to zero');
    check(capital.inventory==(await stock.get()).data()?['valueVnd'],'Capital snapshot uses stock cost');
    final internalBefore=(await stock.get(const GetOptions(source:Source.server))).data()!;
    final availableBefore=FamilyApi.availableStock(internalBefore);
    check(availableBefore>0,'Stock available for family use test');
    final giftQty=availableBefore<500?availableBefore:500;
    Future<Map<String,dynamic>> gift(int q,String id)=>FamilyApi.recordInternalUse(
      householdId:sync.householdId!,actor:sync.currentUser!.uid,id:id,productId:'p1',unit:'kg',
      quantityMilli:q,reason:internalUseReasons.first,note:'Demo');
    var refusedGift=false;
    try{await gift(availableBefore+1,'gift_excess');}catch(_){refusedGift=true;}
    check(refusedGift,'Family use cannot exceed unreserved stock');
    final giftRecord=await gift(giftQty,'gift_smoke');
    await gift(giftQty,'gift_smoke');
    final internalAfter=(await stock.get(const GetOptions(source:Source.server))).data()!;
    check(internalAfter['qtyMilli']==internalBefore['qtyMilli']-giftQty,'Family use posts once');
    check(internalAfter['valueVnd']==internalBefore['valueVnd']-giftRecord['inventoryValueRemovedVnd'],'Family use removes weighted average cost');
    check((await FamilyApi.collection('cashJournal').get()).docs.length==journal.length,'Family use does not change cash');
    check((await FamilyApi.collection('balances').get()).docs.every((d)=>debtDocs.any((old)=>old.id==d.id&&old.data()['balanceVnd']==d.data()['balanceVnd'])),'Family use does not change debt');
    final priceRef=FamilyApi.collection('products').doc('p1');
    final oldPrice=(await priceRef.get(const GetOptions(source:Source.server))).data()!;
    await FamilyApi.updateProductPrices(householdId:sync.householdId!,actor:sync.currentUser!.uid,id:'p1',retail:123000,wholesale:111000,expected:oldPrice);
    final newPrice=(await priceRef.get(const GetOptions(source:Source.server))).data()!;
    check(newPrice['retailVnd']==123000&&newPrice['wholesaleVnd']==111000&&newPrice['baseUnit']==oldPrice['baseUnit'],'Price-only change retains unit');
    runApp(const MaterialApp(home:GrowthDashboard()));
    report('PASS'.toJS);
  } catch (error, stack) { report('FAIL: $error\n$stack'.toJS); }
}
