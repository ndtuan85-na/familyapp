const {test}=require('node:test');
const assert=require('node:assert/strict');
const vm=require('node:vm');
const fs=require('node:fs');
const code=fs.readFileSync('web/familyapp-contacts.js','utf8');
function setup(navigator,secure=true){
  const window={isSecureContext:secure};vm.runInNewContext(code,{window,navigator});return window;
}
test('unsupported iOS-like browser exposes safe fallback',async()=>{
  const w=setup({});assert.equal(w.familyappContactsAvailable(),false);assert.equal(await w.familyappPickContacts(),'[]');
});
test('only explicit name and tel requested; any additional fields omitted',async()=>{
  const w=setup({contacts:{select:async(fields,options)=>{
    assert.equal(JSON.stringify(fields),'["name","tel"]');assert.equal(options.multiple,false);
    return [{name:['Khách A'],tel:['09123','09999'],address:['private']}];
  }}});
  assert.deepEqual(JSON.parse(await w.familyappPickContacts()),[{name:'Khách A',phone:'09123'},{name:'Khách A',phone:'09999'}]);
});
test('cancellation and insecure contexts are harmless',async()=>{
  const w=setup({contacts:{select:async()=>{throw {name:'AbortError'}}}});
  assert.equal(await w.familyappPickContacts(),'[]');
  assert.equal(setup({contacts:{select:()=>{}}},false).familyappContactsAvailable(),false);
});
