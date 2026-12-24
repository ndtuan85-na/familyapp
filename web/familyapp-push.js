window.familyPushEnable=async function(token){
 if(!('serviceWorker' in navigator)||!('PushManager' in window)||!('Notification' in window))throw Error('Thiết bị chưa hỗ trợ Web Push. Trên iPhone hãy thêm ứng dụng vào màn hình chính.');
 if(await Notification.requestPermission()!=='granted')throw Error('Chưa cấp quyền thông báo');
 const call=async data=>{const r=await fetch('https://us-central1-seafood-38304.cloudfunctions.net/registerFamilyPush',{method:'POST',headers:{'Content-Type':'application/json',Authorization:'Bearer '+token},body:JSON.stringify({data})});const j=await r.json();if(!r.ok||j.error)throw Error(j.error?.message||'Không đăng ký được');return j.result;};
 const {publicKey}=await call({keyOnly:true});
 const reg=await navigator.serviceWorker.register(new URL('familyapp-push-sw.js',document.baseURI),{scope:'./'});
 const key=Uint8Array.from(atob(publicKey.replace(/-/g,'+').replace(/_/g,'/').padEnd(Math.ceil(publicKey.length/4)*4,'=')),c=>c.charCodeAt(0));
 let sub=await reg.pushManager.getSubscription();if(!sub)sub=await reg.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:key});
 await call({subscription:sub.toJSON()});return 'Đã bật thông báo trên thiết bị';
};
window.familyPushDisable=async function(){const reg=await navigator.serviceWorker.getRegistration(document.baseURI);const sub=await reg?.pushManager.getSubscription();if(sub)await sub.unsubscribe();if(navigator.clearAppBadge)await navigator.clearAppBadge();};
window.familyPushBadge=function(n){if(navigator.setAppBadge){(n? navigator.setAppBadge(n):navigator.clearAppBadge()).catch(()=>{});}};
