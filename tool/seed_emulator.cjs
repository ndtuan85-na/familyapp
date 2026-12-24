// Must only contact fixed loopback endpoints and demo project.
(async()=>{
  const auth = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key',{
    method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:'smoke@example.test',password:'test-only-password',returnSecureToken:true})
  });
  if (!auth.ok) throw Error(await auth.text());
  const {localId} = await auth.json();
  const second = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key',{
    method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:'partner@example.test',password:'test-only-password',returnSecureToken:true})
  });
  if (!second.ok) throw Error(await second.text());
  const {localId:partnerId} = await second.json();
  const root = 'http://127.0.0.1:8080/v1/projects/demo-familyapp/databases/(default)/documents/';
  async function put(path, fields) {
    const res = await fetch(root+path,{method:'PATCH',headers:{Authorization:'Bearer owner','Content-Type':'application/json'},body:JSON.stringify({fields})});
    if (!res.ok) throw Error(await res.text());
  }
  const str = stringValue=>({stringValue});
  await put('members/'+localId,{householdId:str('smoke_household')});
  await put('members/'+partnerId,{householdId:str('smoke_household')});
  await put('households/smoke_household/products/p1',{name:str('Fake product'),baseUnit:str('kg')});
  await put('households/smoke_household/suppliers/s1',{name:str('Fake supplier')});
  await put('households/smoke_household/customers/c1',{name:str('Fake customer'),phone:str('0000000000'),address:str('Test-only address')});
  console.log('Isolated emulator fixtures ready');
})().catch(error=>{console.error(error);process.exitCode=1;});
