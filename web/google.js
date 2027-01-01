// The Windows launcher exchanges codes locally. Only Windows can open the sealed grant.
let identity;
window.vira_studyAccess = async (clientId, scope, saved) => {
  const desktop = location.origin === 'http://127.0.0.1:2037';
  async function exchange(action, value) {
    if (!desktop) throw new Error('Open the VIRA desktop shortcut');
    const response = await fetch('/_google/' + action, {
      method:'POST', cache:'no-store', redirect:'error', credentials:'omit',
      headers:{'Content-Type':'text/plain','X-VIRA-Auth':'1'},
      body: JSON.stringify({clientId,value})
    });
    if (!response.ok) throw new Error('Google authorization unavailable');
    return response.text();
  }
  if (saved) return exchange('renew',saved);
  if (!window.google?.accounts?.oauth2) {
    identity ??= new Promise((resolve,reject)=>{
      const script=document.createElement('script');
      script.src='https://accounts.google.com/gsi/client';
      script.async=true;
      script.onload=resolve;
      script.onerror=()=>{identity=undefined;reject(new Error('Unable to load Google'));};
      document.head.appendChild(script);
    });
    await identity;
  }
  return new Promise((resolve,reject)=>{
    const oauth=google.accounts.oauth2;
    const options={client_id:clientId,scope,include_granted_scopes:false,
      error_callback:()=>reject(new Error('Sign-in interrupted'))};
    if (desktop) {
      oauth.initCodeClient({...options,ux_mode:'popup',select_account:true,
        callback:r=>r.code && !r.error ? resolve(exchange('connect',r.code)) :
          reject(new Error('Sign-in interrupted'))}).requestCode();
    } else {
      oauth.initTokenClient({...options,prompt:'',
        callback:r=>{
          if(r.error||!r.access_token||!oauth.hasGrantedAllScopes(r,scope)){
            reject(new Error('App data permission unavailable'));
          } else resolve(JSON.stringify({access:r.access_token,grant:''}));
        }}).requestAccessToken();
    }
  });
};
