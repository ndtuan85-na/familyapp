const {test} = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const code=fs.readFileSync('web/familyapp-update.js','utf8');
function setup(fetch) {
  const calls=[];
  const ctx={window:{location:{reload:()=>calls.push('reload')}},document:{baseURI:'https://example.test/familyapp/'},fetch, URL, Date};
  vm.runInNewContext(code,ctx);
  return [ctx.window,calls];
}
test('checks server version from app subdirectory and never forces reload', async()=>{
  let target;
  const [w,events]=setup(async(url,opts)=>{target=url;assert.equal(opts.cache,'no-store');return {ok:true,json:async()=>({version:'0.1.15'})};});
  assert.equal(await w.familyappAvailableVersion(),'0.1.15');
  assert.equal(target.pathname,'/familyapp/familyapp-version.json');
  assert.deepEqual(events,[]);
  w.familyappReload(); assert.deepEqual(events,['reload']);
});
test('offline, HTTP failure and malformed metadata are safe', async()=>{
  for(const fetch of [async()=>{throw Error('offline')},async()=>({ok:false}),async()=>({ok:true,json:async()=>({version:'unknown'})})]){
    const [w,events]=setup(fetch);
    assert.equal(await w.familyappAvailableVersion(),'');
    assert.deepEqual(events,[]);
  }
});
