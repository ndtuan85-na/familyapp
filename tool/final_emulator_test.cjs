// Isolated end-to-end callable + Rules integration. No production credentials.
'use strict';
const assert=require('node:assert/strict');
const admin=require('../functions/node_modules/firebase-admin');
const projectId='demo-familyapp';
process.env.FIRESTORE_EMULATOR_HOST='127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST='127.0.0.1:9099';
process.env.GCLOUD_PROJECT=projectId;
const direct=process.env.FAMILY_DIRECT_HANDLERS==='1';
const handlers=direct?require('../functions/index'):null;
if(!direct)admin.initializeApp({projectId});
const db=admin.firestore(),root=db.doc('households/final_test_'+Date.now());
const ts=()=>({__familyNow:true});
const encode=v=>v instanceof admin.firestore.Timestamp?{__familyTimestamp:[v.seconds,v.nanoseconds]}:Array.isArray(v)?v.map(encode):v&&typeof v==='object'?Object.fromEntries(Object.entries(v).map(([k,x])=>[k,encode(x)])):v;
let count=0;
function check(x,msg){assert.ok(x,msg);console.log('PASS',++count,msg);}
async function user(email,hid){
 const r=await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password:'test-only-password',returnSecureToken:true})});
 const j=await r.json();assert.ok(j.idToken,JSON.stringify(j));
 if(hid)await db.doc('members/'+j.localId).set({householdId:hid});
 return j;
}
async function call(u,name,data,expectError=false){
 if(direct){
  try{const result=await handlers[name].run({data,auth:{uid:u.localId,token:{email:u.email}}});if(expectError)throw new Error('Expected rejection');return result;}
  catch(e){if(expectError&&e.message!=='Expected rejection')return e;throw e;}
 }
 const res=await fetch('http://127.0.0.1:5001/'+projectId+'/us-central1/'+name,{method:'POST',headers:{'Content-Type':'application/json',Authorization:'Bearer '+u.idToken},body:JSON.stringify({data})});
 const j=await res.json();if(expectError){assert.ok(j.error,JSON.stringify(j));return j.error;}
 assert.ok(j.result,JSON.stringify(j));return j.result;
}
const ref=k=>root.collection(k.split('/')[0]).doc(k.split('/')[1]);
const get=async k=>(await ref(k).get()).data();
const w=(path,data,mode='set')=>({path,data,mode});
async function plan(u,writes,extra=[],expectError=false){
 const reads={};for(const k of new Set([...writes.map(x=>x.path),...extra]))reads[k]=encode(await get(k)||null);
 return call(u,'commitFamilyOperation',{householdId:root.id,actor:u.localId,reads,writes},expectError);
}
const line=(n,price=100000)=>({productId:'p',productName:'Cá',unit:'kg',quantityMilli:n,factorMilli:1000,baseMilli:n,unitPrice:price,total:price*n/1000});
const order=(u,n,paid=0)=>({kind:'sale',counterpartyId:'c',lines:[line(n)],grossVnd:n*100,paidVnd:paid,status:'pending',reservationVersion:1,createdBy:u.localId,createdAt:ts(),scheduledAt:ts()});
const fund=u=>'cashFunds/person_'+u.localId;
async function main(){
 const suffix=Date.now();
 const a=await user('a'+suffix+'@example.test',root.id),b=await user('b'+suffix+'@example.test',root.id),outsider=await user('x'+suffix+'@example.test','other_household');
 await ref('products/p').set({name:'Cá',baseUnit:'kg',retailVnd:100000});
 await ref('customers/c').set({name:'Khách'});await ref('suppliers/s').set({name:'NCC'});
 await ref('stock/p').set({qtyMilli:5000,valueVnd:400000,version:1,holds:{}});
 await ref('orders/legacy').set({...order(a,1000),createdAt:admin.firestore.Timestamp.now(),scheduledAt:admin.firestore.Timestamp.now(),reservationVersion:0});
 const mig=await call(a,'migrateReservations',{preview:true});check(mig.orderCount===1,'Preview migration legacy');
 await call(a,'migrateReservations',{});await call(b,'migrateReservations',{});
 check((await get('stock/p')).holds.legacy===1000,'Migration restores pending hold exactly once');
 await call(a,'initCashFunds',{});
 check((await get(fund(a))).balance===0,'Default personal fund initialized');
 // Rules reject direct stock and order mutation using ordinary Auth token.
 for(const [u,k] of [[a,'stock/p'],[a,'orders/legacy'],[a,'cashFunds/person_'+a.localId],[outsider,'stock/p']]){
  const res=await fetch('http://127.0.0.1:8080/v1/projects/'+projectId+'/databases/(default)/documents/'+root.path+'/'+k,{method:'PATCH',headers:{Authorization:'Bearer '+u.idToken,'Content-Type':'application/json'},body:'{"fields":{"qtyMilli":{"integerValue":"999999"}}}'});
  check(res.status===403,'Rules reject '+k);
 }
 await call(outsider,'commitFamilyOperation',{householdId:root.id,actor:outsider.localId,reads:{},writes:[w('stock/p',{})]},true);
 check(true,'Cross household blocked');
 await call(a,'createOrder',{},true);check(true,'Old callable blocked');
 // Overbooking race: both read identical stock, only one can commit.
 const old=await get('stock/p'),reads={'stock/p':encode(old),'orders/a':null,'products/p':encode(await get('products/p'))};
 const plans=[{u:a,k:'a'},{u:b,k:'b'}].map(({u,k})=>call(u,'commitFamilyOperation',{householdId:root.id,actor:u.localId,reads:{...reads,['orders/'+k]:null},writes:[w('orders/'+k,order(u,3000,50000)),w('stock/p',{holds:{...old.holds,[k]:3000}},'merge')]}).then(()=>k,e=>null));
 const won=(await Promise.all(plans)).filter(Boolean);check(won.length===1,'Concurrent reservations only one succeeds');
 const k=won[0],owner=k==='a'?a:b,other=k==='a'?b:a;
 check((await get('stock/p')).qtyMilli===5000,'Reserve does not decrement physical stock');
 check((await get(fund(owner))).balance===50000,'Advance recorded in creator fund');
 await plan(other,[w('orders/'+k,{paidVnd:30000,revision:1,editedBy:other.localId,editedAt:ts()},'merge')]);
 check((await get(fund(other))).balance===-20000,'Advance refund correction attributed to editing actor');
 const st=await get('stock/p'),holds={...st.holds};delete holds[k];
 const posted={kind:'sale',relatedId:k,counterpartyId:'c',lines:[{...line(3000),cogsVnd:240000}],status:'posted',paidVnd:130000,deliveryPaidVnd:100000,deliveryFund:'self',dueVnd:170000,createdBy:other.localId,createdAt:ts(),returnedMilli:{}};
 await plan(other,[w('orders/'+k,{status:'confirmed',documentId:k+'_posted',paidVnd:130000,confirmedBy:other.localId,confirmedAt:ts()},'merge'),w('stock/p',{qtyMilli:2000,valueVnd:160000,version:2,holds}),w('documents/'+k+'_posted',posted),w('balances/customer_c',{balanceVnd:170000})],['products/p']);
 check((await get('stock/p')).qtyMilli===2000&&(await get('stock/p')).holds.legacy===1000,'Delivery decrements stock and releases only own hold');
 check((await get(fund(other))).balance===80000,'Delivery only records incremental receipt');
 const receipt={kind:'collect',counterpartyId:'c',allocations:[{id:k+'_posted',amountVnd:10000}],paidVnd:10000,status:'posted',createdBy:other.localId,createdAt:ts()};
 await plan(other,[w('documents/receipt',receipt),w('documents/'+k+'_posted',{dueVnd:160000},'merge'),w('balances/customer_c',{balanceVnd:160000})]);
 check((await get(fund(other))).balance===90000,'Debt receipt automatically credited');
 await plan(other,[w('stock/p',{qtyMilli:9000,valueVnd:160000,version:3,holds})],[],true);
 check((await get('stock/p')).qtyMilli===2000,'Reject stock inflation without document');
 await plan(other,[w('stock/p',{holds:{}},'merge')],[],true);
 check((await get('stock/p')).holds.legacy===1000,'Reject clearing another order hold');
 await plan(a,[w('products/p',{retailVnd:120000},'merge')]);
 const price=await root.collection('priceHistory').get();
 check(price.docs.some(d=>d.data().before.retailVnd===100000&&d.data().after.retailVnd===120000&&d.data().actor===a.localId),'Price audit before/after actor');
 const transfer={id:'transfer_id',kind:'transfer',from:'person_'+other.localId,to:'person_'+owner.localId,amount:10000,note:'Đối chiếu'};
 await Promise.all([call(other,'cashOperation',transfer),call(other,'cashOperation',transfer)]);
 check((await get(fund(other))).balance===80000&&(await get(fund(owner))).balance===60000,'Transfer atomic and duplicate safe');
 await call(other,'cashOperation',{...transfer,amount:20000},true);check(true,'Reject same transfer ID changed content');
 await call(other,'cashOperation',{...transfer,id:'too_large',amount:999999},true);check(true,'Reject insufficient funds');
 await plan(b,[w('orders/legacy',{status:'cancelled',cancelledBy:b.localId,cancelledAt:ts()},'merge'),w('stock/p',{holds:{}},'merge')]);
 check(Object.keys((await get('stock/p')).holds).length===0,'Cancellation releases legacy reservation');

 // Purchase + correction + supplier return + sale return + expense.
 const purchaseLine=n=>({...line(n,80000),allocatedFeeVnd:0,allocatedDiscountVnd:0});
 const pOrder={kind:'purchase',counterpartyId:'s',lines:[purchaseLine(2000)],grossVnd:160000,paidVnd:100000,feeVnd:0,discountVnd:0,status:'confirmed',documentId:'buy_posted',revision:0,createdAt:ts(),createdBy:a.localId};
 const pDoc={...pOrder,relatedId:'buy',status:'posted',dueVnd:60000,stockVersions:{p:3},returnedMilli:{}};
 const pStock={qtyMilli:4000,valueVnd:320000,version:3,holds:{}};
 await plan(a,[w('orders/buy',pOrder),w('documents/buy_posted',pDoc),w('stock/p',pStock),w('balances/supplier_s',{balanceVnd:60000}),w('products/p',{lastPurchaseVnd:80000},'merge')]);
 check((await get('stock/p')).qtyMilli===4000&&(await get(fund(a))).balance===(a.localId===owner.localId?-40000:-20000),'Purchase cash automatically debited');
 const newOrder={lines:[purchaseLine(3000)],grossVnd:240000,paidVnd:120000,revision:1,editedBy:a.localId,editedAt:ts()};
 const newDoc={...newOrder,dueVnd:120000,stockVersions:{p:4},summary:{grossVnd:240000}};
 // grossVnd is not a root document field in real Flutter purchase docs; fixture retains it.
 delete newDoc.grossVnd;
 await plan(a,[w('orders/buy',newOrder,'merge'),w('documents/buy_posted',newDoc,'merge'),w('stock/p',{qtyMilli:5000,valueVnd:400000,version:4,holds:{}}),w('balances/supplier_s',{balanceVnd:120000}),w('documents/buy_edit',{kind:'purchaseEditAudit',status:'audit',relatedId:'buy',originalId:'buy_posted',createdBy:a.localId,createdAt:ts()})],['products/p']);
 check((await get('stock/p')).qtyMilli===5000&&(await get('balances/supplier_s')).balanceVnd===120000,'Purchase edit adjusts inventory and debt');
 const buyReturn={kind:'purchaseReturn',status:'posted',originalId:'buy_posted',counterpartyId:'s',lines:[{productId:'p',index:0,quantityMilli:3000,baseMilli:3000,refundVnd:240000}],refundVnd:240000,dueReductionVnd:120000,cashRefundVnd:120000,inventoryValueRemovedVnd:240000,profitAdjustmentVnd:0,createdBy:b.localId,createdAt:ts()};
 const priorB=(await get(fund(b))).balance;
 await plan(b,[w('documents/buy_return',buyReturn),w('documents/buy_posted',{returnedMilli:{0:3000},dueVnd:0},'merge'),w('stock/p',{qtyMilli:2000,valueVnd:160000,version:5,holds:{}}),w('balances/supplier_s',{balanceVnd:0})]);
 check((await get(fund(b))).balance===priorB+120000,'Supplier return recognizes net cash refund');
 const saleReturn={kind:'saleReturn',status:'posted',originalId:k+'_posted',counterpartyId:'c',lines:[{productId:'p',index:0,quantityMilli:3000,baseMilli:3000,refundVnd:300000,cogsReversedVnd:240000,restock:true}],refundVnd:300000,dueReductionVnd:160000,cashRefundVnd:140000,cogsReversedVnd:240000,createdBy:b.localId,createdAt:ts()};
 await plan(b,[w('documents/sale_return',saleReturn),w('documents/'+k+'_posted',{returnedMilli:{0:3000},restockedMilli:{0:3000},dueVnd:0},'merge'),w('stock/p',{qtyMilli:5000,valueVnd:400000,version:6,holds:{}}),w('balances/customer_c',{balanceVnd:0})]);
 check((await get(fund(b))).balance===priorB+120000-140000,'Sale return only debits cash portion');
 const exp={kind:'expense',status:'posted',amountVnd:1000,category:'Vận chuyển',periodKey:'2026-12',periodType:'month',createdBy:b.localId,createdAt:ts()};
 await plan(b,[w('documents/expense',exp)]);
 check((await get(fund(b))).balance===priorB+120000-140000-1000,'Expense records actual cash out');
 const growthUrl='http://127.0.0.1:8080/v1/projects/'+projectId+'/databases/(default)/documents/'+root.path+'/growthTargets/2026-12';
 // Admin fixture shows old revenue-only targets remain readable; ordinary writes are tested in Flutter smoke.
 await ref('growthTargets/2026-12').set({revenue:100000,profit:50000,orders:2,actor:a.localId,at:admin.firestore.Timestamp.now()});
 const growth=await fetch(growthUrl,{headers:{Authorization:'Bearer '+b.idToken}});
 check(growth.ok,'Both accounts read shared monthly targets');
 const goalPath='projects/'+projectId+'/databases/(default)/documents/'+root.path+'/growthTargets/2026-12';
 const goalWrite=async(u,orders)=>fetch('http://127.0.0.1:8080/v1/projects/'+projectId+'/databases/(default)/documents:commit',{method:'POST',headers:{Authorization:'Bearer '+u.idToken,'Content-Type':'application/json'},body:JSON.stringify({writes:[{update:{name:goalPath,fields:{revenue:{integerValue:'500000'},profit:{integerValue:'100000'},orders:{integerValue:String(orders)},actor:{stringValue:u.localId}}},updateTransforms:[{fieldPath:'at',setToServerValue:'REQUEST_TIME'}]}]})});
 check((await goalWrite(b,4)).ok,'Rules allow member goal update with three metrics');
 check((await goalWrite(b,-1)).status===403,'Rules reject negative target');
 check((await goalWrite(outsider,4)).status===403,'Rules reject outsider goal update');
 console.log('ALL '+count+' emulator integration checks passed.');
}
main().catch(e=>{console.error(e);process.exitCode=1;}).finally(()=>admin.app().delete());
