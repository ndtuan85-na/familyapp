// Spark edition: no remote push sender, no paid service or external function.
window.familyPushEnable=async function(){
 return 'Thông báo mới sẽ hiện trong ứng dụng khi mở hoặc quay lại. Bản miễn phí không gửi thông báo nền khi đóng ứng dụng.';
};
window.familyPushDisable=async function(){
 try {const reg=await navigator.serviceWorker.getRegistration(document.baseURI);
 const sub=await reg?.pushManager?.getSubscription();if(sub)await sub.unsubscribe();
 if(navigator.clearAppBadge)await navigator.clearAppBadge();}catch(_){}
};
window.familyPushBadge=function(n){if(navigator.setAppBadge){(n?navigator.setAppBadge(n):navigator.clearAppBadge()).catch(()=>{});}};
