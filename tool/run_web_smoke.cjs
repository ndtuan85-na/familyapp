// Isolated browser profile and loopback server; no Firebase initialization.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require(process.env.SMOKE_PLAYWRIGHT || 'playwright');
const root = path.resolve(process.env.SMOKE_DIR || 'build/sqlite-smoke');
const mime = {'.html':'text/html','.js':'application/javascript','.wasm':'application/wasm','.json':'application/json','.css':'text/css'};
const server = http.createServer((req,res)=>{
  const pathname = new URL(req.url, 'http://localhost').pathname;
  const file = path.resolve(root, '.' + (pathname === '/' ? '/index.html' : pathname));
  if (!file.startsWith(root + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) {res.writeHead(404);res.end();return;}
  res.writeHead(200, {'Content-Type': mime[path.extname(file)] || 'application/octet-stream'});
  fs.createReadStream(file).pipe(res);
});
(async()=>{
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  let browser;
  try {
    browser = await chromium.launch({headless:true});
    const page = await browser.newPage();
    const origin = 'http://127.0.0.1:'+server.address().port;
    await page.addInitScript(()=>{window.familyappSmokeReport = message => {window.__smokeResult = message;};});
    page.on('pageerror', error=>console.error(error.message));
    for(const phase of (process.env.SMOKE_PHASES || 'write,reopen').split(',')){
      await page.goto(origin+'/?phase='+phase);
      await page.waitForFunction(()=>typeof window.__smokeResult==='string',{},{timeout:90000});
      const result = await page.evaluate(()=>window.__smokeResult);
      if(result !== 'PASS') throw Error(phase+': '+result);
      console.log('Browser smoke '+phase+': PASS');
    }
  } finally {
    try { if(browser) await browser.close(); } finally {server.close();}
  }
})().catch(error=>{console.error(error);process.exitCode=1;});
