const test=require('node:test');const assert=require('node:assert/strict');const D=require('./domain');
test('delivery surcharge increases debt but not goods discount',()=>{assert.equal(D.saleBalance(1000000,20000,800000,50000),230000);assert.equal(D.saleBalance(1000000,0,1050000,50000),0);assert.throws(()=>D.saleBalance(100,101,0,50));assert.throws(()=>D.saleBalance(100,0,151,50));});
