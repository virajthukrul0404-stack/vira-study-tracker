import {readdirSync, readFileSync, writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
process.chdir(fileURLToPath(new URL('../build/web/',import.meta.url)));
const files=readdirSync('.',{recursive:true,withFileTypes:true}).filter(e=>e.isFile())
  .map(e=>e.parentPath.replaceAll('\\','/')+'/'+e.name)
  .filter(p=>!p.endsWith('.map') && !p.endsWith('.symbols') && !p.endsWith('/flutter_service_worker.js') && !p.endsWith('/offline.js') && !p.endsWith('/.last_build_id')
    && !p.includes('skwasm') && !p.includes('wimp') && !p.includes('/_headers')).sort();
const sum=createHash('sha256');
for(const f of files)sum.update(f).update(readFileSync(f));
const worker=`const cacheName='vira_study-${sum.digest('hex').slice(0,18)}';
const assets=${JSON.stringify(files)};
self.addEventListener('install',e=>e.waitUntil((async()=>{
  const c=await caches.open(cacheName);
  await c.addAll(assets.map(f=>new Request(f,{cache:'reload'})));
  // Update a freshly opened Vira launcher even if an older window is open.
  // Never reload an untagged window or discard an existing editing session.
  if(self.registration.active && (await self.clients.matchAll({type:'window',includeUncontrolled:true})).some(freshLaunch))await self.skipWaiting();
})()));
function freshLaunch(client){
  const stamp=Number(new URL(client.url).searchParams.get('viraLaunch'));
  return stamp>0 && Math.abs(Date.now()-stamp)<15000;
}
self.addEventListener('activate',e=>e.waitUntil((async()=>{
  for(const name of await caches.keys()){
    if(name.startsWith('vira_study-') && name!==cacheName) await caches.delete(name);
  }
  await self.clients.claim();
  for(const client of await self.clients.matchAll({type:'window'})){
    // The navigation's fetch cannot finish until activation has settled.
    if(freshLaunch(client))void client.navigate(self.registration.scope).catch(()=>{});
  }
})()));
self.addEventListener('fetch',e=>{
  const url=new URL(e.request.url);
  if(url.origin!==location.origin||e.request.method!=='GET') return;
  e.respondWith((async()=>{
    const c=await caches.open(cacheName);
    const hit=await c.match(e.request.mode==='navigate'?'./index.html':e.request,{ignoreSearch:true});
    return hit||fetch(e.request);
  })());
});`;
writeFileSync('offline.js',worker);
console.log('Precached files:',files.length);
