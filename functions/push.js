'use strict';
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {onDocumentCreated}=require('firebase-functions/v2/firestore');
const {defineSecret}=require('firebase-functions/params');
const webpush=require('web-push');
const {createHash}=require('node:crypto');
const privateKey=defineSecret('WEB_PUSH_PRIVATE_KEY');
const publicKey=defineSecret('WEB_PUSH_PUBLIC_KEY');
const hash=s=>createHash('sha256').update(s).digest('hex');
exports.setup=({db})=>({
 registerFamilyPush:onCall({secrets:[publicKey]},async r=>{
  const uid=r.auth?.uid;if(!uid)throw new HttpsError('unauthenticated','Login required');
  const member=await db.doc(`members/${uid}`).get();if(!member.data()?.householdId)throw new HttpsError('permission-denied','No household');
  if(r.data?.keyOnly)return {publicKey:publicKey.value()};
  const s=r.data?.subscription; const endpoint=s?.endpoint;
  if(typeof endpoint!=='string'||endpoint.length>2048)throw new HttpsError('invalid-argument','Endpoint');
  const u=new URL(endpoint);if(u.protocol!=='https:'||u.port||u.username||u.password||!(/(^|\.)push\.apple\.com$|^fcm\.googleapis\.com$|^updates\.push\.services\.mozilla\.com$/.test(u.hostname)))throw new HttpsError('invalid-argument','Push provider');
  const ref=db.doc(`familyPushDevices/${hash(endpoint)}`);
  if(r.data?.remove){await db.runTransaction(async tx=>{const old=await tx.get(ref);if(old.data()?.uid===uid)tx.delete(ref);});return {ok:true};}
  if(!s.keys||!/^[-_A-Za-z0-9]{80,100}$/.test(s.keys.p256dh)||!/^[-_A-Za-z0-9]{20,30}$/.test(s.keys.auth))throw new HttpsError('invalid-argument','Keys');
  await ref.set({uid,householdId:member.data().householdId,subscription:{endpoint,keys:s.keys}});return {ok:true};
 }),
 sendFamilyPush:onDocumentCreated({document:'households/{hid}/notifications/{id}',secrets:[publicKey,privateKey]},async event=>{
  const row=event.data?.data();if(!row?.createdBy)return;
  const hid=event.params.hid;const members=await db.collection('members').where('householdId','==',hid).get();
  if(!members.docs.some(m=>m.id===row.createdBy))return;
  const devices=await db.collection('familyPushDevices').where('householdId','==',hid).get();
  webpush.setVapidDetails('https://ndtuan85-na.github.io/familyapp/',publicKey.value(),privateKey.value());
  await Promise.all(devices.docs.map(async d=>{
   const v=d.data();if(v.uid===row.createdBy||!members.docs.some(m=>m.id===v.uid))return;
   try{await webpush.sendNotification(v.subscription,JSON.stringify({id:event.params.id,title:'Tâm An · Hoạt động mới',body:String(row.title||'Có thao tác mới').slice(0,120)}),{TTL:86400});}
   catch(e){if([404,410].includes(e.statusCode))await d.ref.delete();else console.error('Push failed',e.statusCode||'unknown');}
  }));
 })
});
