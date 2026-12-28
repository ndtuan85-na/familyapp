'use strict';
const D=require('./domain');
const {createHash}=require('node:crypto');
const {isDeepStrictEqual:equal}=require('node:util');
const int=(n,label='Số',min=0)=>D.integer(n??0,label,min);
const hash=s=>createHash('sha256').update(s).digest('hex');
const id=s=>{D.assert(typeof s==='string'&&/^[A-Za-z0-9_-]{1,150}$/.test(s)&&!['__proto__','constructor','prototype'].includes(s),'Mã không hợp lệ');return s;};
const add=(m,k,n)=>{const v=(m.get(k)||0)+n;D.assert(Number.isSafeInteger(v),'Vượt giới hạn số');m.set(k,v);};
const prices=['retailVnd','wholesaleVnd','wholesaleConfigured','lastPurchaseVnd','retailThresholdMilli','retailThresholdVnd'];
const collections=new Set(['orders','stock','documents','balances','products','customers','suppliers','notifications','deliverySchedules']);
const pathKey=p=>{D.assert(typeof p==='string','Đường dẫn không hợp lệ');const [c,k,...rest]=p.split('/');D.assert(collections.has(c)&&!rest.length,'Không có quyền ghi đường dẫn');id(k);return p;};
const pending=o=>o?.kind==='sale'&&o.status==='pending';
function demand(o){
 const m=new Map();if(!pending(o))return m;
 for(const l of D.normalizeLines(o.lines))add(m,id(l.productId),l.baseMilli);
 return m;
}
function held(h){let n=0;for(const [k,v] of Object.entries(h||{})){id(k);n+=int(v,'Giữ hàng',1);D.assert(Number.isSafeInteger(n),'Giữ hàng vượt giới hạn');}return n;}
function deltaStock(m,doc,sign){
 if(!doc||doc.status!=='posted')return;
 const kind=doc.kind;
 if(!['purchase','sale','purchaseReturn','saleReturn'].includes(kind))return;
 const lines=doc.lines;D.assert(Array.isArray(lines)&&lines.length>0&&lines.length<=100,'Dòng chứng từ không hợp lệ');
 if(kind==='sale'||kind==='purchase'){
  const normalized=D.normalizeLines(lines);
  normalized.forEach((l,i)=>{D.assert(lines[i].baseMilli===l.baseMilli&&lines[i].total===l.total,'Chứng từ sai quy đổi hoặc thành tiền');add(m,id(l.productId),sign*l.baseMilli*(kind==='sale'?-1:1));});
 }else for(const l of lines){
  if(kind==='saleReturn'&&!l.restock)continue;
  add(m,id(l.productId),sign*int(l.baseMilli,'Lượng trả',1)*(kind==='purchaseReturn'?-1:1));
 }
}
function priceChanges(before,after){
 const old={},next={};for(const k of prices)if(!equal(before?.[k]??null,after?.[k]??null)){
  old[k]=before?.[k]??null;next[k]=after?.[k]??null;
  if(k==='wholesaleConfigured')D.assert(typeof next[k]==='boolean'||next[k]===null,'Giá sỉ không hợp lệ');
  else if(next[k]!==null)int(next[k],k);
 }
 return Object.keys(next).length?{before:old,after:next}:null;
}
// Cash is a movement, not an accrual. A pending sale advance is recorded
// separately; confirmation records only the additional collection.
function cashMovements(changes,actor){
 const rows=[];
 const emit=(key,kind,amount,method='',fund='self')=>{
  if(!amount)return;D.assert(Number.isSafeInteger(amount),'Tiền quỹ không hợp lệ');
  rows.push({key,kind,delta:amount,method,fund,actor});
 };
 for(const [key,{before:b,after:a}] of changes){
  if(!a)continue;
  if(key.startsWith('orders/')&&a.kind==='sale'){
   const was=pending(b)?int(b.paidVnd):0;
   if(pending(a))emit(key,'saleAdvance',int(a.paidVnd)-was);
   else if(a.status==='cancelled'&&pending(b))emit(key,'saleAdvanceRefund',-was);
  }
  if(!key.startsWith('documents/')||a.status!=='posted')continue;
  if(a.kind==='purchase')emit(key,b?'purchasePaymentCorrection':'purchasePayment',-(int(a.paidVnd)-(b?.status==='posted'?int(b.paidVnd):0)));
  if(b)continue;
  if(a.kind==='sale') {
   const order=a.relatedId?changes.get('orders/'+a.relatedId):null;
   const advance=pending(order?.before)?int(order.before.paidVnd):0;
   const receipt=int(a.paidVnd)-advance;
   D.assert(receipt>=0,'Thu tiền giao hàng không hợp lệ');
   if(order)D.assert(receipt===int(a.deliveryPaidVnd),'Tiền thu giao hàng không khớp');
   emit(key,'salePayment',receipt,a.deliveryPaymentMethod||'cash',a.deliveryFund||'self');
  }
  if(a.kind==='collect')emit(key,'collect',int(a.paidVnd),a.paymentMethod);
  if(a.kind==='paySupplier')emit(key,'paySupplier',-int(a.paidVnd),a.paymentMethod);
  if(a.kind==='expense')emit(key,'expense',-int(a.amountVnd));
  if(a.kind==='saleReturn')emit(key,'saleReturn',-int(a.cashRefundVnd));
  if(a.kind==='purchaseReturn')emit(key,'purchaseReturn',int(a.cashRefundVnd));
 }
 return rows;
}
function validateFinancialLinks(changes,old){
 const reductions=new Map(),values=new Map(),returns=new Map(),versions=new Map();
 const lookup=k=>changes.get(k)?.after??old.get(k);
 const addValue=(k,v)=>add(values,k,v);
 const assertLines=(d)=>{
  for(const l of D.normalizeLines(d.lines)){
   const p=lookup('products/'+l.productId);
   D.assert(p,'Không tìm thấy mặt hàng '+l.productId);
   D.assert(l.unit===p.baseUnit?l.factorMilli===1000:(p.units?.[l.unit]===l.factorMilli||p.units?.[l.unit]===-1),'Đơn vị quy đổi không hợp lệ');
  }
 };
 for(const [key,{before:b,after:a}] of changes){
  const [c,k]=key.split('/');
  if(c==='orders'&&(!b||!equal(a.lines,b.lines)))assertLines(a);
  if(c!=='documents'||a.status!=='posted')continue;
  if(['sale','purchase'].includes(a.kind)){
   if(!b){
    for(const row of a.lines)add(versions,row.productId,1);
   }else if(a.kind==='purchase'&&a.revision===(b.revision||0)+1){
    D.assert(b.lines.length===a.lines.length,'Không thay đổi số dòng phiếu nhập');
    D.assert(!Object.values(b.returnedMilli||{}).some(x=>x>0),'Phiếu đã trả hàng');
    const gross=b.lines.reduce((n,l)=>n+int(l.total),0);
    D.assert(int(b.dueVnd)===gross+int(b.feeVnd)-int(b.discountVnd)-int(b.paidVnd),'Phiếu đã thanh toán công nợ');
    for(let i=0;i<b.lines.length;i++){
     const x=b.lines[i],y=a.lines[i];
     D.assert(x.productId===y.productId&&x.unit===y.unit&&x.factorMilli===y.factorMilli,'Không đổi hàng, đơn vị, hệ số khi sửa phiếu nhập');
    }
    for(const pid of new Set(b.lines.map(l=>l.productId))){
     D.assert(old.get('stock/'+pid)?.version===b.stockVersions?.[pid],'Tồn kho đã phát sinh giao dịch sau phiếu nhập');
     add(versions,pid,1);
    }
   }
  }
  if(['sale','purchase'].includes(a.kind)&&(!b||!equal(a.lines,b.lines))){
   assertLines(a);
   if(a.kind==='purchase'){
    const cost=(l)=>int(l.total)+int(l.allocatedFeeVnd)-int(l.allocatedDiscountVnd);
    const fee=a.lines.reduce((n,l)=>n+int(l.allocatedFeeVnd),0),discount=a.lines.reduce((n,l)=>n+int(l.allocatedDiscountVnd),0);
    D.assert(fee===int(a.feeVnd)&&discount===int(a.discountVnd),'Phân bổ phí/giảm giá không khớp');
    for(const l of b?.lines||[])addValue(l.productId,-cost(l));
    for(const l of a.lines)addValue(l.productId,cost(l));
   }else {
    D.assert(!b,'Không đổi dòng hàng bán đã giao');
    const running=new Map();
    for(const l of a.lines){
     const current=running.get(l.productId)||{...old.get('stock/'+l.productId)};
     const n=int(l.baseMilli,'Lượng bán',1);
     D.assert(int(current.qtyMilli)>=n,'Không đủ tồn thực');
     const v=int(current.valueVnd),expected=n===current.qtyMilli?v:Math.round(v*n/current.qtyMilli);
     D.assert(int(l.cogsVnd)===expected,'Giá vốn bán không khớp');
     running.set(l.productId,{qtyMilli:current.qtyMilli-n,valueVnd:v-expected});
     addValue(l.productId,-expected);
    }
   }
  }
  if(b)continue;
  if(['collect','paySupplier'].includes(a.kind)){
   const al=a.allocations;D.assert(Array.isArray(al)&&al.length>0&&al.length<=100,'Thiếu phân bổ công nợ');
   const seen=new Set();let sum=0;
   for(const l of al){
    const origin=changes.get('documents/'+id(l.id));
    D.assert(!seen.has(l.id)&&origin?.before?.status==='posted'&&origin.before.kind===(a.kind==='collect'?'sale':'purchase')&&origin.before.counterpartyId===a.counterpartyId,'Phân bổ sai chứng từ');
    seen.add(l.id);const n=int(l.amountVnd,'Phân bổ',1);sum+=n;add(reductions,l.id,n);
   }
   D.assert(sum===int(a.paidVnd,'Thanh toán',1),'Phân bổ khác tiền thanh toán');
  }
  if(['saleReturn','purchaseReturn'].includes(a.kind)){
   const source=changes.get('documents/'+id(a.originalId));
   D.assert(source?.before?.kind===(a.kind==='saleReturn'?'sale':'purchase')&&source.before.counterpartyId===a.counterpartyId,'Phiếu trả không khớp chứng từ gốc');
   D.assert(!returns.has(a.originalId),'Chỉ xử lý một phiếu trả cho mỗi chứng từ');returns.set(a.originalId,a);
   const o=source.before, nextReturned={...o.returnedMilli},nextRestocked={...o.restockedMilli},seen=new Set(),byProd=new Map();
   let refund=0,cogs=0;
   const total=o.lines.reduce((n,l)=>n+int(l.total),0);
   const discount=int(o.discountVnd);
   let assigned=0;
   const discounts=o.lines.map((l,i)=>{const d=i===o.lines.length-1?discount-assigned:total?Math.floor(discount*l.total/total):0;assigned+=d;return d;});
   for(const row of a.lines){
    const i=int(row.index),l=o.lines[i],n=int(row.quantityMilli,'Số lượng trả',1);
    D.assert(l&&!seen.has(i)&&l.productId===row.productId,'Dòng trả sai');seen.add(i);
    const was=int(nextReturned[i]),after=was+n,q=int(l.quantityMilli,'Lượng gốc',1);
    D.assert(after<=q&&n*l.factorMilli/1000===row.baseMilli,'Lượng trả vượt chứng từ');
    nextReturned[i]=after;
    const lineCost=a.kind==='saleReturn'?int(l.total)-discounts[i]:int(l.total)+int(l.allocatedFeeVnd)-int(l.allocatedDiscountVnd);
    const part=Math.round(lineCost*after/q)-Math.round(lineCost*was/q);
    D.assert(part===row.refundVnd,'Tiền trả không khớp');refund+=part;
    if(a.kind==='purchaseReturn')add(byProd,l.productId,row.baseMilli);
    else if(row.restock){
     const wasRestocked=int(nextRestocked[i]),restocked=wasRestocked+n;
     D.assert(restocked<=after&&l.cogsVnd!==undefined,'Không đủ giá vốn hoàn');
     const cost=Math.round(l.cogsVnd*restocked/q)-Math.round(l.cogsVnd*wasRestocked/q);
     D.assert(cost===row.cogsReversedVnd,'Giá vốn hoàn không khớp');
     nextRestocked[i]=restocked;cogs+=cost;addValue(l.productId,cost);
    }
   }
   D.assert(equal(nextReturned,source.after.returnedMilli||{}),'Lượng đã trả sai');
   if(a.kind==='saleReturn')D.assert(equal(nextRestocked,source.after.restockedMilli||{})&&int(a.cogsReversedVnd)===cogs,'Giá vốn hoàn sai');
   const reduce=Math.min(refund,int(o.dueVnd));
   D.assert(refund===int(a.refundVnd)&&reduce===int(a.dueReductionVnd)&&refund-reduce===int(a.cashRefundVnd),'Số tiền hoàn sai');
   add(reductions,a.originalId,reduce);
   for(const pid of new Set(a.lines.filter(l=>a.kind==='purchaseReturn'||l.restock).map(l=>l.productId)))add(versions,pid,1);
   if(a.kind==='purchaseReturn'){
    let removed=0;
    for(const [pid,n] of byProd){
     const st=old.get('stock/'+pid);D.assert(st&&int(st.qtyMilli)>=n,'Không đủ tồn trả');
     const v=Math.round(st.valueVnd*n/st.qtyMilli);removed+=v;addValue(pid,-v);
    }
    D.assert(removed===int(a.inventoryValueRemovedVnd)&&refund-removed===a.profitAdjustmentVnd,'Giá vốn trả NCC sai');
   }
  }
 }
 for(const [k,{before:b,after:a}] of changes){
  if(k.startsWith('documents/')&&b&&['sale','purchase'].includes(a.kind)){
   const edited=a.kind==='purchase'&&a.revision===(b.revision||0)+1;
   if(!edited)D.assert(int(b.dueVnd)-int(a.dueVnd)===(reductions.get(k.slice(10))||0),'Điều chỉnh nợ không có chứng từ');
   if(!returns.has(k.slice(10)))D.assert(equal(a.returnedMilli,b.returnedMilli)&&equal(a.restockedMilli,b.restockedMilli),'Không tự sửa lượng đã trả');
  }
  if(k.startsWith('stock/')){
   D.assert(int(a.valueVnd)-int(b?.valueVnd)===(values.get(k.slice(6))||0),'Giá trị tồn không khớp chứng từ');
   D.assert(int(a.version)-int(b?.version)===(versions.get(k.slice(6))||0),'Phiên bản tồn kho không khớp chứng từ');
   versions.delete(k.slice(6));
   values.delete(k.slice(6));
  }
 }
 D.assert([...values.values()].every(n=>n===0)&&[...versions.values()].every(n=>n===0),'Thiếu ghi nhận giá trị tồn hoặc phiên bản');
}
function validateChanges(changes){
 const qty=new Map(), due=new Map(), holdChanges=new Map(), touched=new Set();
 const partyKey=d=>(d.kind==='sale'?'customer_':'supplier_')+id(d.counterpartyId);
 for(const [key,{before:b,after:a}] of changes){
  const [c,k]=key.split('/');
  D.assert(a!==null,'Không xóa chứng từ qua giao dịch');
  if(c==='orders'){
   D.assert(['sale','purchase'].includes(a.kind)&&['pending','confirmed','cancelled'].includes(a.status),'Trạng thái đơn không hợp lệ');
   D.assert(!b||b.kind===a.kind,'Không đổi loại đơn');
   D.assert(!b||b.status==='pending'||b.status===a.status,'Không mở lại đơn đã kết thúc');
   if(!b||!equal(b.lines,a.lines)||b.status!==a.status||b.paidVnd!==a.paidVnd||b.discountVnd!==a.discountVnd||b.surchargeVnd!==a.surchargeVnd||b.feeVnd!==a.feeVnd){
    const lines=D.normalizeLines(a.lines);
    const gross=lines.reduce((n,l)=>n+l.total,0);
    const total=gross-int(a.discountVnd)+int(a.kind==='sale'?a.surchargeVnd:a.feeVnd);
    D.assert(int(a.discountVnd)<=gross&&int(a.paidVnd)<=total,'Tiền đơn không hợp lệ');
    if(a.status==='confirmed'){
     const posted=changes.get('documents/'+id(a.documentId));
     D.assert(posted?.after?.relatedId===k&&posted.after.kind===a.kind&&posted.after.status==='posted','Thiếu chứng từ xác nhận');
     D.assert(equal(D.normalizeLines(posted.after.lines),lines),'Dòng xác nhận khác đơn');
    }
   }
   const old=demand(b),next=demand(a);
   for(const pid of new Set([...old.keys(),...next.keys()])){
    if((old.get(pid)||0)===(next.get(pid)||0))continue;
    const m=holdChanges.get(pid)||new Map();m.set(k,next.get(pid)||0);holdChanges.set(pid,m);touched.add(pid);
   }
  }
  if(c==='documents'){
   D.assert(['purchase','sale','collect','paySupplier','expense','saleReturn','purchaseReturn','saleEditAudit','purchaseEditAudit'].includes(a.kind),'Loại chứng từ không hỗ trợ');
   D.assert(!b||b.kind===a.kind,'Không đổi loại chứng từ');
   D.assert(!b||b.status===a.status,'Không đổi trạng thái chứng từ');
   if(b&&a.kind!=='purchase'&&a.kind!=='sale')D.assert(equal(a,b),'Chứng từ đã ghi không được sửa');
   if(b&&['purchase','sale'].includes(a.kind)){
    const allowed=new Set(['dueVnd','updatedAt','returnedMilli','restockedMilli']);
    if(a.kind==='purchase'&&a.revision===(b.revision||0)+1){
     D.assert([...changes.values()].some(x=>x.after?.kind==='purchaseEditAudit'&&x.after.originalId===k),'Thiếu nhật ký sửa phiếu nhập');
     ['revision','editedBy','editedAt','counterpartyId','counterpartyName','lines','feeVnd','discountVnd','paidVnd','stockVersions','summary'].forEach(x=>allowed.add(x));
    }
    for(const field of new Set([...Object.keys(a),...Object.keys(b)]))if(!allowed.has(field))D.assert(equal(a[field],b[field]),'Không được sửa '+field+' trên chứng từ đã ghi');
   }
   if(a.status==='posted'&&['purchase','sale'].includes(a.kind)){
    int(a.dueVnd,'Công nợ');
    if(!b||!equal(a.lines,b.lines)||a.paidVnd!==b.paidVnd||a.discountVnd!==b.discountVnd||a.feeVnd!==b.feeVnd){
     const gross=D.normalizeLines(a.lines).reduce((n,l)=>n+l.total,0);
     const total=gross-int(a.discountVnd)+int(a.kind==='sale'?a.surchargeVnd:a.feeVnd);
     D.assert(gross>=int(a.discountVnd)&&total-int(a.paidVnd)===a.dueVnd,'Công nợ không khớp chứng từ');
    }
    if(b)add(due,partyKey(b),-int(b.dueVnd));
    add(due,partyKey(a),int(a.dueVnd));
   }
   if(!b||!equal(b.lines,a.lines)){deltaStock(qty,b,-1);deltaStock(qty,a,1);}
  }
 }
 for(const [key,{before:b,after:a}] of changes){
  const [c,k]=key.split('/');
  if(c==='stock'){
   const beforeQty=int(b?.qtyMilli,'Tồn cũ'), afterQty=int(a.qtyMilli,'Tồn kho');
   int(a.valueVnd,'Giá trị tồn');int(a.version,'Phiên bản tồn');
   D.assert(afterQty-beforeQty===(qty.get(k)||0),'Thay đổi tồn kho không khớp chứng từ '+k);
   const expected={...b?.holds};
   for(const [oid,n] of holdChanges.get(k)||[])if(n)expected[oid]=n;else delete expected[oid];
   D.assert(equal(expected,a.holds||{}),'Giữ hàng không khớp đơn '+k);
   // Migration can expose overbooking from legacy records. Do not worsen it.
   const deficit=Math.max(0,held(expected)-afterQty),oldDeficit=Math.max(0,held(b?.holds)-beforeQty);
   D.assert(deficit<=oldDeficit,'SALE_STOCK_LIMIT: Không đủ tồn kê '+k);
   touched.delete(k);qty.delete(k);
  }
  if(c==='balances'){
   D.assert(int(a.balanceVnd)-int(b?.balanceVnd)===(due.get(k)||0),'Công nợ tổng không khớp chứng từ '+k);
   due.delete(k);
  }
 }
 D.assert(touched.size===0&&[...qty.values()].every(n=>n===0),'Thiếu cập nhật tồn kho');
 D.assert([...due.values()].every(n=>n===0),'Thiếu cập nhật công nợ');
 return true;
}
function migrationPlan(orders,stocks){
 const byProduct=new Map(),oldOrders=[];
 for(const [oid,o] of orders){
  if(o.status==='processing')throw Error('Có phiếu đang xử lý từ phiên bản cũ: '+oid+'. Đối chiếu chứng từ trước khi migration.');
  if(o.status!=='pending')continue;
  const lines=D.normalizeLines(o.lines);
  for(const [pid,n] of demand(o)){
   if(!byProduct.has(pid))byProduct.set(pid,{});
   byProduct.get(pid)[oid]=n;
  }
  if((pending(o)&&o.reservationVersion!==1)||o.lines.some((l,i)=>l.baseMilli!==lines[i].baseMilli))
   oldOrders.push([oid,{reservationVersion:1,lines:o.lines.map((l,i)=>({...l,baseMilli:lines[i].baseMilli}))}]);
 }
 const result=[],conflicts=[];
 for(const pid of new Set([...stocks.keys(),...byProduct.keys()])){
  const old=stocks.get(pid)||{},holds=byProduct.get(pid)||{};
  const missing=held(holds)-int(old.qtyMilli);
  if(missing>0)conflicts.push({productId:pid,missingMilli:missing});
  if(!equal(old.holds||{},holds))result.push([pid,{qtyMilli:0,valueVnd:0,version:0,...old,holds}]);
 }
 return {stocks:result,orders:oldOrders,conflicts};
}
function setup({db,admin,root,invalid}){
 const {onCall,HttpsError}=require('firebase-functions/v2/https');
 const stamp=()=>admin.firestore.FieldValue.serverTimestamp();
 const encode=v=>{
  if(v instanceof admin.firestore.Timestamp)return {__familyTimestamp:[v.seconds,v.nanoseconds]};
  if(Array.isArray(v))return v.map(encode);
  if(v&&typeof v==='object')return Object.fromEntries(Object.entries(v).map(([k,x])=>[k,encode(x)]));
  return v;
 };
 const decode=(v,now)=>{
  if(Array.isArray(v))return v.map(x=>decode(x,now));
  if(v&&typeof v==='object'){
   if(Object.keys(v).length===1&&v.__familyNow===true)return now;
   if(Object.keys(v).length===1&&Array.isArray(v.__familyTimestamp))return new admin.firestore.Timestamp(...v.__familyTimestamp);
   D.assert(!Object.keys(v).some(k=>['__proto__','constructor','prototype'].includes(k)),'Trường không hợp lệ');
   return Object.fromEntries(Object.entries(v).map(([k,x])=>[k,decode(x,now)]));
  }
  return v;
 };
 const member=async(req)=>{
  const h=await root(req.auth?.uid);
  if(req.data?.householdId&&req.data.householdId!==h.id)throw new HttpsError('permission-denied','Sai hộ gia đình');
  if(req.data?.actor&&req.data.actor!==req.auth.uid)throw new HttpsError('permission-denied','Sai tài khoản');
  return h;
 };
 async function migrate(h,preview=false){
  const meta=h.collection('system').doc('familyV999');
  return db.runTransaction(async tx=>{
   const marker=await tx.get(meta);
   if(marker.exists&&!preview)return {alreadyMigrated:true};
   const [orders,stocks]=await Promise.all([tx.get(h.collection('orders')),tx.get(h.collection('stock'))]);
   const plan=migrationPlan(new Map(orders.docs.map(d=>[d.id,d.data()])),new Map(stocks.docs.map(d=>[d.id,d.data()])));
   const summary={orderCount:plan.orders.length,stockCount:plan.stocks.length,conflicts:plan.conflicts};
   if(preview)return summary;
   D.assert(plan.orders.length+plan.stocks.length<450,'Migration quá 449 thay đổi; cần migration bảo trì theo lô.');
   for(const [k,v] of plan.orders)tx.update(h.collection('orders').doc(k),v);
   for(const [k,v] of plan.stocks)tx.set(h.collection('stock').doc(k),v);
   tx.create(meta,{...summary,at:stamp(),version:1});
   return summary;
  });
 }
 const migrateReservations=onCall({timeoutSeconds:120},async req=>{try{return await migrate(await member(req),req.data?.preview===true);}catch(e){throw invalid(e);}});
 const fundId=uid=>'person_'+id(uid);
 const commitFamilyOperation=onCall({timeoutSeconds:120},async req=>{try{
  const h=await member(req),actor=req.auth.uid,b=req.data;
  D.assert(Array.isArray(b.writes)&&b.writes.length>=1&&b.writes.length<=350,'Giao dịch quá lớn');
  D.assert(b.reads&&typeof b.reads==='object'&&Object.keys(b.reads).length<=400,'Danh sách đọc quá lớn');
  await migrate(h);
  const now=admin.firestore.Timestamp.now();
  return await db.runTransaction(async tx=>{
   const refs=new Map();for(const p of [...Object.keys(b.reads),...b.writes.map(w=>w.path)])refs.set(pathKey(p),h.collection(p.split('/')[0]).doc(p.split('/')[1]));
   const snapshots=await tx.getAll(...refs.values());
   const old=new Map([...refs.keys()].map((k,i)=>[k,snapshots[i].data()||null]));
   for(const [k,v] of Object.entries(b.reads))if(!equal(encode(old.get(k)),v))throw new HttpsError('aborted','Dữ liệu đã đổi, đang đọc lại');
   const changes=new Map();
   for(const w of b.writes){
    const previous=changes.get(w.path)?.after??old.get(w.path);
    D.assert(['set','merge','update'].includes(w.mode),'Thao tác không hỗ trợ');
    if(w.mode==='update')D.assert(previous,'Dữ liệu không tồn tại');
    const data=decode(w.data,now);
    D.assert(data&&typeof data==='object'&&!Array.isArray(data),'Dữ liệu không hợp lệ');
    const after=w.mode==='set'?data:{...previous,...data};
    const before=old.get(w.path);
    if(before&&!Object.hasOwn(b.reads,w.path)&&!changes.has(w.path)&&!w.path.startsWith('notifications/'))throw new HttpsError('aborted','Thiếu dữ liệu đọc mới trước khi sửa');
    if(!before&&['orders','documents','notifications','deliverySchedules','customers','suppliers'].includes(w.path.split('/')[0])){
     if(after.createdBy!==undefined)D.assert(after.createdBy===actor,'Sai người thao tác');
    }
    if(before?.createdAt!==undefined)D.assert(equal(after.createdAt,before.createdAt),'Không đổi ngày tạo');
    if(before?.createdBy!==undefined)D.assert(after.createdBy===before.createdBy,'Không đổi người tạo');
    for(const field of ['editedBy','confirmedBy','cancelledBy','updatedBy'])if(after[field]!==before?.[field]&&after[field]!==undefined)D.assert(after[field]===actor,'Sai người thao tác');
    if(w.path.startsWith('products/')&&before)D.assert(after.baseUnit===before.baseUnit,'Không đổi đơn vị chuẩn đã tạo');
    changes.set(w.path,{before,after});
   }
   validateChanges(changes);
   validateFinancialLinks(changes,old);
   const movements=cashMovements(changes,actor);
   const members=await tx.get(db.collection('members').where('householdId','==',h.id));
   D.assert(members.docs.some(d=>d.id===actor),'Tài khoản không còn thuộc hộ này');
   const others=members.docs.filter(x=>x.id!==actor);
   const funds=new Map();
   for(const m of movements){
    D.assert(['self','other'].includes(m.fund),'Quỹ không hợp lệ');
    const owner=m.fund==='other'?(others.length===1?others[0].id:null):actor;
    D.assert(owner,'Không xác định được quỹ người còn lại');
    m.owner=owner;m.fundId=fundId(owner);
    const key=hash(m.key+'|'+m.kind+'|'+JSON.stringify(encode(changes.get(m.key).after)));
    m.journal=h.collection('cashJournal').doc('auto_'+key);
    if(!funds.has(m.fundId))funds.set(m.fundId,{owner,ref:h.collection('cashFunds').doc(m.fundId),delta:0});
    funds.get(m.fundId).delta+=m.delta;
   }
   for(const f of funds.values())f.before=(await tx.get(f.ref)).data()||{};
   const audits=[];
   const source=[...changes.keys()].find(k=>k.startsWith('documents/')&&changes.get(k).after.kind==='purchaseEditAudit')||
      [...changes.keys()].find(k=>k.startsWith('documents/')&&changes.get(k).after.kind==='purchase')||'master';
   for(const [k,{before,after}] of changes)if(k.startsWith('products/')){
    const diff=priceChanges(before,after);if(diff)audits.push({productId:k.split('/')[1],productName:after.name||'',...diff,source,actor,at:now});
   }
   D.assert(changes.size+funds.size+movements.length+audits.length<490,'Giao dịch quá nhiều bản ghi; chia phiếu.');
   for(const [k,{after}] of changes)tx.set(refs.get(k),after);
   for(const f of funds.values()){
    const balance=(f.before.balance||0)+f.delta;D.assert(Number.isSafeInteger(balance),'Số dư ngoài giới hạn');
    tx.set(f.ref,{name:f.before.name||('Quỹ '+(f.owner===actor?(req.auth.token.email||actor):f.owner)),owner:f.owner,balance,updatedAt:now},{merge:true});
   }
   for(const m of movements)tx.create(m.journal,{kind:m.kind,from:m.delta<0?m.fundId:'',to:m.delta>0?m.fundId:'',amount:Math.abs(m.delta),delta:m.delta,
    source:m.key,sourceId:m.key.split('/')[1],method:m.method||'',actor,owner:m.owner,note:m.kind,at:now});
   for(const a of audits)tx.create(h.collection('priceHistory').doc(),a);
   return {ok:true};
  });
 }catch(e){throw invalid(e);}});
 const cashOperation=onCall(async req=>{try{
  const h=await member(req),actor=req.auth.uid,b=req.data;
  const key=id(b.id),kind=b.kind,amount=int(b.amount,'Số tiền',1),note=D.bounded(b.note,'Lý do',300);
  D.assert(['in','out','transfer'].includes(kind),'Loại giao dịch quỹ');
  const from=kind==='in'?'':id(b.from),to=kind==='out'?'':id(b.to);
  D.assert(from!==to,'Hai quỹ phải khác nhau');
  const fingerprint=hash(JSON.stringify({actor,kind,from,to,amount,note}));
  const journal=h.collection('cashJournal').doc('manual_'+key);
  return await db.runTransaction(async tx=>{
   const old=await tx.get(journal);
   if(old.exists){D.assert(old.data().fingerprint===fingerprint,'Mã giao dịch đã dùng với nội dung khác');return {ok:true,alreadyPosted:true};}
   const members=await tx.get(db.collection('members').where('householdId','==',h.id));
   const owners=new Set(members.docs.map(d=>d.id));
   D.assert(owners.has(actor),'Tài khoản không còn thuộc hộ này');
   const refs=new Map([from,to].filter(Boolean).map(k=>[k,h.collection('cashFunds').doc(k)]));
   const docs=await tx.getAll(...refs.values()),funds=new Map([...refs.keys()].map((k,i)=>[k,docs[i].data()]));
   for(const k of refs.keys()){
    if(!funds.get(k)){
     const owner=k.startsWith('person_')?k.slice(7):'';
     D.assert(owners.has(owner),'Quỹ không tồn tại');funds.set(k,{owner,name:'Quỹ '+owner,balance:0});
    }
   }
   if(from)D.assert(funds.get(from).owner===actor,'Chỉ được chi hoặc chuyển từ quỹ của chính mình');
   if(kind==='transfer')D.assert(funds.get(from).balance>=amount,'Quỹ không đủ tiền');
   for(const [k,f] of funds){
    const balance=(f.balance||0)+(k===to?amount:-amount);D.assert(Number.isSafeInteger(balance),'Số dư ngoài giới hạn');
    tx.set(refs.get(k),{...f,balance,updatedAt:stamp()});
   }
   tx.create(journal,{kind,from,to,amount,note,actor,fingerprint,at:stamp()});
   tx.create(h.collection('notifications').doc('cash_'+hash(key)),{type:'cashMovement',title:kind==='transfer'?'Đã chuyển quỹ':'Đã điều chỉnh quỹ',body:note,orderId:key,readBy:[],createdBy:actor,createdAt:stamp()});
   return {ok:true};
  });
 }catch(e){throw invalid(e);}});
 const initCashFunds=onCall(async req=>{try{
  const h=await member(req),members=await db.collection('members').where('householdId','==',h.id).get();
  const users=await admin.auth().getUsers(members.docs.map(d=>({uid:d.id})));
  await db.runTransaction(async tx=>{
   const refs=members.docs.map(d=>h.collection('cashFunds').doc(fundId(d.id)));
   if(!refs.length)return;
   const snaps=await tx.getAll(...refs);
   refs.forEach((r,i)=>{const uid=members.docs[i].id,email=users.users.find(u=>u.uid===uid)?.email||uid;
    if(!snaps[i].exists)tx.create(r,{owner:uid,name:'Quỹ '+email,balance:0,updatedAt:stamp()});
    else tx.update(r,{name:'Quỹ '+email});
   });
  });return {ok:true};
 }catch(e){throw invalid(e);}});
 const deleteFamilyMaster=onCall(async req=>{try{
  const h=await member(req),{kind,id:key}=req.data;id(key);
  D.assert(['products','customers','suppliers'].includes(kind),'Loại danh mục');
  await db.runTransaction(async tx=>{
   const refs=['orders','documents','entries','deliverySchedules'].map(c=>h.collection(c));
   const snapshots=await Promise.all(refs.map(r=>tx.get(r)));
   const linked=snapshots.some(s=>s.docs.some(d=>{
    const v=d.data();return kind==='products'?(v.productId===key||v.lines?.some(l=>l.productId===key)):(v.counterpartyId===key||v.customerIds?.includes(key));
   }));
   D.assert(!linked,'Danh mục đã được sử dụng');
   const other=h.collection(kind==='products'?'stock':'balances').doc(kind==='products'?key:(kind==='customers'?'customer_':'supplier_')+key);
   const s=await tx.get(other);
   D.assert(!s.exists||(!s.data().qtyMilli&&!s.data().balanceVnd&&!held(s.data().holds)),'Còn tồn hoặc công nợ');
   tx.delete(h.collection(kind).doc(key));if(s.exists)tx.delete(other);
  });return {ok:true};
 }catch(e){throw invalid(e);}});
 return {commitFamilyOperation,migrateReservations,cashOperation,initCashFunds,deleteFamilyMaster};
}
module.exports={setup,migrationPlan,validateChanges,validateFinancialLinks,cashMovements,priceChanges};
