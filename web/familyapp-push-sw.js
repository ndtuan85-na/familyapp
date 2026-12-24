self.addEventListener('push', event => {
  let p={};try{p=event.data.json();}catch(_){}
  event.waitUntil((async()=>{
    await self.registration.showNotification(p.title||'Tâm An',{body:p.body||'Có hoạt động mới',tag:p.id||'familyapp',icon:'icons/Icon-192.png'});
    if(self.navigator.setAppBadge) await self.navigator.setAppBadge().catch(()=>{});
  })());
});
self.addEventListener('notificationclick',event=>{event.notification.close();event.waitUntil((async()=>{const url=self.registration.scope;const clients=await self.clients.matchAll({type:'window',includeUncontrolled:true});for(const c of clients){if(c.url.startsWith(url)){await c.focus();return;}}await self.clients.openWindow(url);})());});
