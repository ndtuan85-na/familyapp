// TEST ONLY: direct callable handler adapter for restricted environments where
// Firebase Functions emulator cannot create its Unix socket. Never deploy.
'use strict';
const http=require('node:http');
if(process.env.FIRESTORE_EMULATOR_HOST!=='127.0.0.1:8080'||
   process.env.FIREBASE_AUTH_EMULATOR_HOST!=='127.0.0.1:9099'||
   process.env.GCLOUD_PROJECT!=='demo-familyapp')throw Error('Demo emulator only');
const functions=require('../functions/index');
const admin=require('../functions/node_modules/firebase-admin');
const server=http.createServer(async(req,res)=>{
 res.setHeader('Access-Control-Allow-Origin','*');
 res.setHeader('Access-Control-Allow-Headers','authorization,content-type');
 res.setHeader('Access-Control-Allow-Methods','POST,OPTIONS');
 res.setHeader('Content-Type','application/json');
 if(req.method==='OPTIONS'){res.writeHead(204);return res.end();}
 try{
  const match=/^\/demo-familyapp\/us-central1\/([A-Za-z]+)$/.exec(req.url);
  if(req.method!=='POST'||!match||typeof functions[match[1]]?.run!=='function')throw Error('Unknown local callable');
  const token=await admin.auth().verifyIdToken((req.headers.authorization||'').replace(/^Bearer /,''));
  let raw='';for await(const chunk of req){raw+=chunk;if(raw.length>10*1024*1024)throw Error('Payload too large');}
  const result=await functions[match[1]].run({data:JSON.parse(raw).data,auth:{uid:token.uid,token}});
  res.end(JSON.stringify({result}));
 }catch(e){
  res.statusCode=e.httpErrorCode?.status||400;
  res.end(JSON.stringify({error:{status:(e.code||'failed-precondition').replace(/-/g,'_').toUpperCase(),message:e.message}}));
 }
});
server.listen(5001,'127.0.0.1',()=>console.log('Local demo callable adapter ready'));
