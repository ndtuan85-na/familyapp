'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {migrationPlan,validateChanges,cashMovements,priceChanges}=require('./family_commit');
const line=(n)=>({productId:'p',unit:'kg',quantityMilli:n,factorMilli:1000,baseMilli:n,unitPrice:1000,total:n});
const order=(n)=>({kind:'sale',status:'pending',lines:[line(n)],paidVnd:1000,grossVnd:n,reservationVersion:1});
const change=(b,a)=>({before:b,after:a});
test('migration sums duplicate lines and preserves legacy overbooking as deficit',()=>{
 const a={...order(4000),reservationVersion:0,lines:[line(2000),line(2000)]};
 const b={...order(3000),reservationVersion:0};
 const result=migrationPlan(new Map([['a',a],['b',b]]),new Map([['p',{qtyMilli:5000,valueVnd:4000,holds:{stale:1000}}]]));
 assert.deepEqual(result.stocks[0][1].holds,{a:4000,b:3000});assert.equal(result.conflicts[0].missingMilli,2000);
 assert.equal(result.orders.length,2);
});
test('server refuses reservation without corresponding stock hold, and rejects stock oversell',()=>{
 assert.throws(()=>validateChanges(new Map([['orders/a',change(null,order(5000))]])),/Thiếu cập nhật tồn/);
 assert.throws(()=>validateChanges(new Map([['orders/a',change(null,order(5000))],['stock/p',change({qtyMilli:4000,holds:{},valueVnd:100,version:1},{qtyMilli:4000,holds:{a:5000},valueVnd:100,version:1})]])),/SALE_STOCK_LIMIT/);
});
test('server refuses forged inventory movement without a posted document',()=>{
 assert.throws(()=>validateChanges(new Map([['stock/p',change({qtyMilli:3000,holds:{},valueVnd:10,version:1},{qtyMilli:9000,holds:{},valueVnd:10,version:2})]])),/không khớp chứng từ/);
});
test('cash advance, correction, delivery extra and refunds are distinct',()=>{
 assert.equal(cashMovements(new Map([['orders/a',change(null,order(5000))]]),'u')[0].delta,1000);
 assert.equal(cashMovements(new Map([['orders/a',change(order(5000),{...order(5000),paidVnd:500})]]),'u')[0].delta,-500);
 const c=new Map([['orders/a',change(order(5000),{...order(5000),status:'confirmed',paidVnd:2500})],['documents/a_posted',change(null,{kind:'sale',status:'posted',relatedId:'a',paidVnd:2500,deliveryPaidVnd:1500})]]);
 assert.equal(cashMovements(c,'v')[0].delta,1500);
 assert.equal(cashMovements(new Map([['orders/a',change(order(5000),{...order(5000),status:'cancelled'})]]),'v')[0].delta,-1000);
});
test('price audit includes cost and configured wholesale/threshold and omits no-op',()=>{
 assert.equal(priceChanges({retailVnd:10},{retailVnd:10}),null);
 assert.deepEqual(priceChanges({lastPurchaseVnd:10,retailVnd:20},{lastPurchaseVnd:15,retailVnd:20,wholesaleConfigured:true}),{before:{wholesaleConfigured:null,lastPurchaseVnd:10},after:{wholesaleConfigured:true,lastPurchaseVnd:15}});
});
