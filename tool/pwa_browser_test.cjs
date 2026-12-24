// Local shell test only. Stub Flutter bootstrap, never access Firebase, and use
// a temporary browser profile. Flutter runtime/SQLite is covered by run_web_smoke.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const http = require('node:http');
const path = require('node:path');
const { chromium } = require(process.env.SMOKE_PLAYWRIGHT || 'playwright');
const root = path.resolve('web'), base = '/familyapp/';
const files = {'.html':'text/html', '.js':'application/javascript', '.json':'application/manifest+json', '.png':'image/png'};
const server = http.createServer((req,res) => {
  const url = new URL(req.url, 'http://localhost');
  if (!url.pathname.startsWith(base)) {res.writeHead(404);return res.end();}
  const name = url.pathname.slice(base.length) || 'index.html';
  const file = path.resolve(root,name);
  if (!file.startsWith(root + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) {res.writeHead(404);return res.end();}
  res.setHeader('Content-Type',files[path.extname(file)] || 'application/octet-stream');
  res.setHeader('Cache-Control','no-store');
  if(name === 'flutter_bootstrap.js') return res.end('// intentionally stubbed in shell-only test');
  if(name === 'index.html') return res.end(fs.readFileSync(file,'utf8').replace('$FLUTTER_BASE_HREF',base));
  res.end(fs.readFileSync(file));
});
(async()=>{
  await new Promise(r=>server.listen(0,'127.0.0.1',r));
  let browser;
  try{
    const executablePath = process.env.CHROMIUM_BIN || undefined;
    browser = await chromium.launch({headless:true, executablePath});
    const page = await browser.newPage({viewport:{width:390,height:844}, isMobile:true, hasTouch:true});
    let requestErrors = [];
    page.on('pageerror', e => requestErrors.push(e.message));
    await page.goto('http://127.0.0.1:'+server.address().port+base);
    assert.equal(await page.evaluate(()=>document.documentElement.lang),'vi');
    assert.equal(await page.evaluate(()=>document.querySelector('link[rel=manifest]').href), 'http://127.0.0.1:'+server.address().port+base+'manifest.json');
    await page.waitForFunction(()=>document.querySelector('#familyapp-splash img').naturalWidth===180);
    const cdp=await page.context().newCDPSession(page);
    const manifest=await cdp.send('Page.getAppManifest');
    assert.equal(manifest.errors.filter(x=>x.critical).length,0);
    assert.equal(JSON.parse(manifest.data).display,'standalone');
    assert.equal(await page.evaluate(()=>window.familyappAvailableVersion()),'0.1.11');
    await page.route('**/familyapp-version.json?*', route=>route.fulfill({contentType:'application/json',body:'{"version":"0.2.0"}'}));
    assert.equal(await page.evaluate(()=>window.familyappAvailableVersion()),'0.2.0');
    await page.unroute('**/familyapp-version.json?*');
    await page.context().setOffline(true);
    assert.equal(await page.evaluate(()=>window.familyappAvailableVersion()),'');
    assert.deepEqual(requestErrors,[]);
    console.log('PASS: mobile viewport, manifest, icon, same-origin update, offline-safe version check (Flutter stub only)');
  }finally {
    try{if(browser) await browser.close();}finally{server.close();}
  }
})().catch(e=>{console.error(e);process.exitCode=1;});
