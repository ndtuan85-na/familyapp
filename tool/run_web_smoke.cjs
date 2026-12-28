// Isolated browser profile and loopback server; mimics the GitHub Pages subpath.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { chromium, webkit } = require(process.env.SMOKE_PLAYWRIGHT || 'playwright');
const browserType = process.env.SMOKE_BROWSER === 'webkit' ? webkit : chromium;
const root = path.resolve(process.env.SMOKE_DIR || 'build/sqlite-smoke');
const base = '/familyapp/';
const mime = {'.html':'text/html','.js':'application/javascript','.wasm':'application/wasm','.json':'application/json','.css':'text/css'};
const server = http.createServer((req,res)=>{
  const pathname = new URL(req.url, 'http://localhost').pathname;
  const file = path.resolve(root, pathname.startsWith(base) ? './'+(pathname.slice(base.length) || 'index.html') : '../outside');
  if (!file.startsWith(root + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) {
    console.error('HTTP 404 '+pathname); res.writeHead(404);res.end();return;
  }
  res.writeHead(200, {'Content-Type': mime[path.extname(file)] || 'application/octet-stream', 'Cache-Control':'no-store'});
  fs.createReadStream(file).pipe(res);
});
(async()=>{
  for(const asset of ['index.html','sqlite3.wasm','sqflite_sw.js']) {
    if(!fs.existsSync(path.join(root,asset)) || !fs.statSync(path.join(root,asset)).size) throw Error('Missing build asset: '+asset);
  }
  const html = fs.readFileSync(path.join(root,'index.html'),'utf8');
  if (!html.includes('<base href="/familyapp/"')) throw Error('Wrong base href in smoke build');
  await new Promise((resolve,reject)=>{server.once('error',reject);server.listen(0,'127.0.0.1',resolve);});
  let browser;
  try {
    browser = await browserType.launch({headless:true,...(process.env.SMOKE_CHROMIUM_PATH?{executablePath:process.env.SMOKE_CHROMIUM_PATH}:{})});
    const page = await browser.newPage();
    const origin = 'http://127.0.0.1:'+server.address().port;
    await page.addInitScript(()=>{window.familyappSmokeReport = message => {window.__smokeResult = message;};});
    page.on('pageerror', error=>console.error('Browser error:',error.message));
    page.on('console', message=>console.log('Browser '+message.type()+': '+message.text()));
    page.on('requestfailed', request=>console.error('Request failed:',request.url(), request.failure()?.errorText));
    page.on('response', response=>{if(response.status()>=400) console.error('HTTP '+response.status()+': '+response.url());});
    for(const phase of (process.env.SMOKE_PHASES || 'write,reopen').split(',')){
      await page.goto(origin+base+'?phase='+encodeURIComponent(phase));
      await page.waitForFunction(()=>typeof window.__smokeResult==='string',{},{timeout:90000});
      const result = await page.evaluate(()=>window.__smokeResult);
      if(result !== 'PASS') throw Error(phase+': '+result);
      console.log('Browser smoke '+phase+': PASS');
    }
  } finally {
    try { if(browser) await browser.close(); } finally {server.close();}
  }
})().catch(error=>{console.error(error);process.exitCode=1;});
