// Local-only, no production. Requires npm firebase (see CI).
const assert=require('node:assert/strict');
const {initializeApp,deleteApp}=require('firebase/app');
const {getAuth,connectAuthEmulator,createUserWithEmailAndPassword}=require('firebase/auth');
const {getFirestore,connectFirestoreEmulator,doc,collection,query,where,getDocs,getDoc,setDoc,runTransaction,serverTimestamp}=require('firebase/firestore');
const projectId='demo-familyapp',hid='spark_test';
const root='http://127.0.0.1:8080/v1/projects/'+projectId+'/databases/(default)/documents/';
let passed=0;const ok=(name)=>{console.log('PASS',++passed,name)};
async function reject(f,name){let failed=false;try{await f()}catch(e){failed=e.code==='permission-denied'||e.code==='failed-precondition'}assert(failed,name);ok(name)}
async function main(){
 const clients=[];
 try{
 for(let i=0;i<3;i++){
  const app=initializeApp({projectId,apiKey:'fake-api-key',appId:'1:123:web:spark'},'test'+i);
  const auth=getAuth(app);connectAuthEmulator(auth,'http://127.0.0.1:9099',{disableWarnings:true});
  const res=await createUserWithEmailAndPassword(auth,'spark'+i+'@example.test','test-only-password');
  const fs=getFirestore(app);connectFirestoreEmulator(fs,'127.0.0.1',8080);
  clients.push({app,fs,uid:res.user.uid});
  const body={fields:{householdId:{stringValue:i===2?'outsider':hid},email:{stringValue:'spark'+i+'@example.test'}}};
  const seed=await fetch(root+'members/'+res.user.uid,{method:'PATCH',headers:{Authorization:'Bearer owner','Content-Type':'application/json'},body:JSON.stringify(body)});
  assert(seed.ok,await seed.text());
 }
 const [a,b,c]=clients;
 const ref=(client,col,id)=>doc(client.fs,'households',hid,col,id);
 const mark=x=>ref(x,'system','sparkRevision');
 const fund=(x,owner)=>ref(x,'cashFunds','person_'+owner.uid);
 const stamp=()=>serverTimestamp();
 const q=query(collection(a.fs,'members'),where('householdId','==',hid));
 assert.equal((await getDocs(q)).size,2);ok('Two members can discover partners via scoped query');
 await reject(()=>getDocs(collection(a.fs,'members')),'Unscoped member query denied');
 await reject(()=>getDoc(ref(c,'cashFunds','person_'+a.uid)),'Outsider cannot read cash');
 await reject(()=>setDoc(ref(a,'stock','p'),{qtyMilli:5000,valueVnd:100000,version:1,holds:{},reservedMilli:0}),'Direct stock write without transaction marker denied');
 await runTransaction(a.fs,async t=>{
   assert(!(await t.get(mark(a))).exists());
   t.set(mark(a),{version:1,actor:a.uid,at:stamp(),conflicts:[]});
   t.set(ref(a,'stock','p'),{qtyMilli:5000,valueVnd:100000,version:1,holds:{},reservedMilli:0});
   t.set(fund(a,a),{owner:a.uid,name:'A',balance:200000,updatedAt:stamp()});
   t.set(fund(a,b),{owner:b.uid,name:'B',balance:0,updatedAt:stamp()});
 });ok('First migration and initial funds atomic');
 assert.equal((await getDoc(fund(b,a))).data().balance,200000);ok('Second member can read first member fund');
 await runTransaction(a.fs,async t=>{
   const m=await t.get(mark(a)),fa=await t.get(fund(a,a)),fb=await t.get(fund(a,b));
   assert.equal(fa.data().balance,200000);assert.equal(fb.data().balance,0);
   t.update(mark(a),{version:m.data().version+1,actor:a.uid,at:stamp()});
   t.update(fund(a,a),{name:'Quỹ Tuấn'});t.update(fund(a,b),{name:'Quỹ Uyên'});
 });
 assert.equal((await getDoc(fund(b,a))).data().name,'Quỹ Tuấn');
 assert.equal((await getDoc(fund(b,b))).data().name,'Quỹ Uyên');
 assert.equal((await getDoc(fund(b,a))).data().balance,200000);
 assert.equal((await getDoc(fund(b,b))).data().balance,0);ok('Rename both funds preserves money and syncs to partner');
 const transfer=(x,id,n)=>runTransaction(x.fs,async t=>{
  const m=await t.get(mark(x)),j=await t.get(ref(x,'cashJournal',id));
  if(j.exists())return;
  const from=await t.get(fund(x,a)),to=await t.get(fund(x,b));
  if(from.data().balance<n)throw Error('insufficient');
  t.update(mark(x),{version:m.data().version+1,actor:x.uid,at:stamp()});
  t.update(fund(x,a),{balance:from.data().balance-n,updatedAt:stamp()});
  t.update(fund(x,b),{balance:to.data().balance+n,updatedAt:stamp()});
  t.set(ref(x,'cashJournal',id),{kind:'transfer',from:'person_'+a.uid,to:'person_'+b.uid,amount:n,note:'Test',actor:x.uid,at:stamp()});
 });
 await Promise.all([transfer(a,'manual_same',50000),transfer(a,'manual_same',50000)]);
 assert.equal((await getDoc(fund(a,a))).data().balance,150000);
 assert.equal((await getDoc(fund(b,b))).data().balance,50000);ok('Concurrent identical transfer posts once');
 const reserve=(x,id,n)=>runTransaction(x.fs,async t=>{
  const m=await t.get(mark(x)),s=await t.get(ref(x,'stock','p')),data=s.data();
  if(data.qtyMilli-data.reservedMilli<n)throw Error('Stock limit');
  t.update(mark(x),{version:m.data().version+1,actor:x.uid,at:stamp()});
  t.update(ref(x,'stock','p'),{holds:{...data.holds,[id]:n},reservedMilli:data.reservedMilli+n});
  t.set(ref(x,'orders',id),{kind:'sale',status:'pending',createdBy:x.uid});
 });
 const attempts=await Promise.allSettled([reserve(a,'a',4000),reserve(b,'b',4000)]);
 assert.equal(attempts.filter(r=>r.status==='fulfilled').length,1);
 assert.equal((await getDoc(ref(b,'stock','p'))).data().reservedMilli,4000);ok('Concurrent reservations cannot both oversell');
 await reject(()=>runTransaction(a.fs,async t=>{
   const m=await t.get(mark(a));await t.get(ref(a,'stock','p'));
   t.update(mark(a),{version:m.data().version+1,actor:a.uid,at:stamp()});
   t.update(ref(a,'stock','p'),{reservedMilli:6000});
 }),'Rules reject declared over-reservation');
 await reject(()=>setDoc(ref(a,'cashJournal','manual_same'),{amount:1}),'Journal cannot be rewritten');
 await runTransaction(a.fs,async t=>{
  const m=await t.get(mark(a));t.update(mark(a),{version:m.data().version+1,actor:a.uid,at:stamp()});
  t.set(ref(a,'priceHistory','ph'),{before:{retailVnd:100},after:{retailVnd:120},actor:a.uid,at:stamp()});
 });assert((await getDoc(ref(b,'priceHistory','ph'))).exists());ok('Other account reads price history');
 await setDoc(ref(a,'growthTargets','2026-12'),{revenue:1000,profit:100,orders:10,actor:a.uid,at:stamp()});
 assert.equal((await getDoc(ref(b,'growthTargets','2026-12'))).data().orders,10);ok('Shared monthly goals');
 await reject(()=>setDoc(ref(b,'growthTargets','2026-12'),{revenue:-1,profit:0,orders:0,actor:b.uid,at:stamp()}),'Negative target denied');
 await reject(()=>setDoc(ref(c,'growthTargets','2026-12'),{revenue:100,profit:0,orders:0,actor:c.uid,at:stamp()}),'Outsider cannot write goals');
 // Independent catalog: two phones share an empty group, without stock/cash writes.
 const groupRef=(x,id)=>ref(x,'customerGroups',id);
 const groupId=Buffer.from('khu c','utf8').toString('base64url');
 const createGroup=(x,id,name,extra={})=>runTransaction(x.fs,async t=>{
   const m=await t.get(mark(x)), g=await t.get(groupRef(x,id));
   if(g.exists())return g.data().name;
   t.update(mark(x),{version:m.data().version+1,actor:x.uid,at:stamp()});
   t.set(groupRef(x,id),{name,createdBy:x.uid,createdAt:stamp(),...extra});
   return name;
 });
 const stockBefore=(await getDoc(ref(a,'stock','p'))).data();
 const fundsBefore=[(await getDoc(fund(a,a))).data().balance,(await getDoc(fund(a,b))).data().balance];
 await Promise.all([createGroup(a,groupId,'Khu C'),createGroup(b,groupId,'Khu C')]);
 assert.equal((await getDoc(groupRef(b,groupId))).data().name,'Khu C');
 assert.equal((await getDocs(collection(b.fs,'households',hid,'customerGroups'))).size,1);
 assert.deepEqual((await getDoc(ref(a,'stock','p'))).data(),stockBefore);
 assert.deepEqual([(await getDoc(fund(a,a))).data().balance,(await getDoc(fund(a,b))).data().balance],fundsBefore);
 ok('Concurrent group create idempotent; stock and cash unchanged');
 await reject(()=>getDoc(groupRef(c,groupId)),'Outsider cannot read group');
 await reject(()=>setDoc(groupRef(a,'direct'),{name:'Direct',createdBy:a.uid,createdAt:stamp()}),'Direct group write denied');
 await reject(()=>createGroup(a,'invalid','Test',{extra:1}),'Unknown group field rejected');
 await reject(()=>runTransaction(a.fs,async t=>{
   const m=await t.get(mark(a));await t.get(groupRef(a,groupId));
   t.update(mark(a),{version:m.data().version+1,actor:a.uid,at:stamp()});
   t.update(groupRef(a,groupId),{name:'Renamed'});
 }),'Existing group cannot be overwritten');
 // Preorder rules: saving demand does not reserve; conversion atomic with source and order.
 const pre=(x,id)=>ref(x,'preorders',id);
 const pLine={productId:'p',productName:'Cá thu',quantityMilli:750,unit:'kg',note:'Cắt khúc'};
 const makePre=(x,id)=>runTransaction(x.fs,async t=>{
  const m=await t.get(mark(x));
  t.update(mark(x),{version:m.data().version+1,actor:x.uid,at:stamp()});
  t.set(pre(x,id),{status:'open',revision:1,lines:[pLine],createdBy:x.uid,createdAt:stamp(),updatedBy:x.uid,updatedAt:stamp(),convertedIds:[],counterpartyName:id});
 });
 await makePre(a,'preA');await makePre(b,'preB');
 assert.equal((await getDoc(ref(a,'stock','p'))).data().reservedMilli,4000);ok('Preorders do not reserve stock');
 await reject(()=>getDoc(pre(c,'preA')),'Outsider cannot read preorders');
 await reject(()=>setDoc(pre(a,'preA'),{status:'cancelled'},{merge:true}),'Direct preorder mutation denied');
 const convert=(x,id)=>runTransaction(x.fs,async t=>{
  const m=await t.get(mark(x)),p=await t.get(pre(x,id)),s=await t.get(ref(x,'stock','p')),saleId='sale_'+id;
  const sale=await t.get(ref(x,'orders',saleId));
  if(sale.exists())return saleId;
  if(s.data().qtyMilli-s.data().reservedMilli<750)throw Error('stock shortage '+id);
  t.update(mark(x),{version:m.data().version+1,actor:x.uid,at:stamp()});
  t.update(ref(x,'stock','p'),{holds:{...s.data().holds,[saleId]:750},reservedMilli:s.data().reservedMilli+750});
  t.set(ref(x,'orders',saleId),{kind:'sale',status:'pending',preorderId:id,preorderRevision:1,createdBy:x.uid,createdAt:stamp(),lines:[pLine]});
  t.update(pre(x,id),{status:'converted',revision:2,lines:[],convertedIds:[saleId],updatedAt:stamp(),updatedBy:x.uid});
  return saleId;
 });
 const conv=await Promise.allSettled([convert(a,'preA'),convert(b,'preB')]);
 assert.equal(conv.filter(r=>r.status==='fulfilled').length,1);
 const winner=conv[0].status==='fulfilled'?[a,'preA']:[b,'preB'];
 assert.equal(await convert(...winner),'sale_'+winner[1]);
 assert.equal((await getDoc(ref(a,'stock','p'))).data().reservedMilli,4750);ok('Concurrent conversions reserve once; retry idempotent');
 console.log('ALL',passed,'Spark emulator checks passed.');
 }finally{await Promise.all(clients.map(x=>deleteApp(x.app)))}
}
main().catch(e=>{console.error(e);process.exitCode=1})
