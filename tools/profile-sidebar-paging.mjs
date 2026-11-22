// Operates only on an explicitly selected agent-owned Codex Plus CDP port.
// Expands and restores existing sidebar lists; it does not open/send chats.
import fs from 'node:fs/promises';
const [port, output = 'scratch/sidebar-paging-profile', mode = 'direct'] = process.argv.slice(2);
if (!/^\d+$/.test(port || '')) throw Error('An explicit agent-owned CDP port is required');
if (!['direct','mouse'].includes(mode)) throw Error('Mode must be direct or mouse');
const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const target = targets.find(t => t.type === 'page' && t.url === 'app://-/index.html');
if (!target) throw Error('Exact main app target missing');
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((resolve,reject) => { ws.onopen=resolve; ws.onerror=reject; });
let id=0;
const pending=new Map();
ws.onmessage=event => {
  const message=JSON.parse(event.data), entry=pending.get(message.id);
  if (!entry) return;
  pending.delete(message.id); clearTimeout(entry.timer);
  if (message.error) entry.reject(Error(JSON.stringify(message.error)));
  else entry.resolve(message.result);
};
function cdp(method,params={}) {
  return new Promise((resolve,reject) => {
    const key=++id, timer=setTimeout(() => { pending.delete(key); reject(Error(`Timed out: ${method}`)); },30000);
    pending.set(key,{resolve,reject,timer});
    ws.send(JSON.stringify({id:key,method,params}));
  });
}
async function evaluate(expression) {
  const result=await cdp('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true});
  if(result.exceptionDetails) throw Error(JSON.stringify(result.exceptionDetails));
  return result.result.value;
}
const delay=ms=>new Promise(resolve=>setTimeout(resolve,ms));
try {
  await cdp('Page.bringToFront');
  await delay(500);
  const surface = await evaluate(`({visibility:document.visibilityState,url:location.href})`);
  console.log(JSON.stringify({surface}));
  const inventory=await evaluate(`Array.from(document.querySelectorAll('[data-codex-plus-sidebar-pager]')).map(p=>({key:p.getAttribute('data-codex-plus-sidebar-pager'),label:p.closest('[role="list"]')?.getAttribute('aria-label')}))`);
  await cdp('Profiler.enable');
  await cdp('Profiler.setSamplingInterval',{interval:500});
  const results=[];
  for (const {key} of inventory) {
    if (!/^[a-z]+$/.test(key)) throw Error('Unexpected sidebar section key');
    const expression=`(() => {
      const pager=document.querySelector('[data-codex-plus-sidebar-pager="${key}"]');
      const list=pager.closest('[role="list"]');
      const snapshot=()=>({label:list.getAttribute('aria-label'),loaded:list.getAttribute('data-codex-plus-sidebar-loaded'),rows:list.children.length,visibleRows:Array.from(list.children).filter(r=>r!==pager&&!r.hidden&&r.style.display!=='none').length});
      const before=snapshot();
      const button=pager.querySelector('[data-codex-plus-sidebar-action="more"]');
      if(!button||button.hidden) return {key:'${key}',skipped:true,before};
      const start=performance.now();
      button.click();
      const handlerMs=performance.now()-start;
      return {key:'${key}',before,after:snapshot(),handlerMs};
    })()`;
    await cdp('Profiler.start');
    let result;
    if (mode === 'mouse') {
      const inspect=`(() => {
        const pager=document.querySelector('[data-codex-plus-sidebar-pager="${key}"]'), list=pager.closest('[role="list"]');
        const button=pager.querySelector('[data-codex-plus-sidebar-action="more"]');
        button.scrollIntoView({block:'center'});
        const r=button.getBoundingClientRect();
        return {loaded:list.getAttribute('data-codex-plus-sidebar-loaded'),rows:list.children.length,x:r.x+r.width/2,y:r.y+r.height/2,width:r.width,height:r.height,hidden:button.hidden};
      })()`;
      const before=await evaluate(inspect);
      if(before.hidden||before.width<=0||before.height<=0) throw Error('Pager button has no visible layout');
      const start=performance.now();
      await cdp('Input.dispatchMouseEvent',{type:'mousePressed',button:'left',buttons:1,clickCount:1,x:before.x,y:before.y});
      await cdp('Input.dispatchMouseEvent',{type:'mouseReleased',button:'left',buttons:0,clickCount:1,x:before.x,y:before.y});
      const after=await evaluate(inspect);
      if(Number(after.loaded)!==Number(before.loaded)+3) throw Error('Mouse activation must reveal exactly one page');
      result={key,mode,before,after,roundTripMs:performance.now()-start};
    } else result=await evaluate(expression);
    await delay(1000);
    const {profile}=await cdp('Profiler.stop');
    const samples=new Map();
    for(let i=0;i<(profile.samples||[]).length;i++) samples.set(profile.samples[i],(samples.get(profile.samples[i])||0)+profile.timeDeltas[i]);
    result.hotspots=profile.nodes.map(n=>({name:n.callFrame.functionName,line:n.callFrame.lineNumber+1,ms:(samples.get(n.id)||0)/1000})).sort((a,b)=>b.ms-a.ms).slice(0,20);
    await fs.writeFile(`${output}-${key}.cpuprofile`,JSON.stringify(profile));
    result.collapse=await evaluate(`(() => {
      const pager=document.querySelector('[data-codex-plus-sidebar-pager="${key}"]'), list=pager.closest('[role="list"]');
      const button=pager.querySelector('[data-codex-plus-sidebar-action="less"]');
      if(!button.hidden)button.click();
      return {loaded:list.getAttribute('data-codex-plus-sidebar-loaded'),visibleRows:Array.from(list.children).filter(r=>r!==pager&&!r.hidden&&r.style.display!=='none').length};
    })()`);
    results.push(result);
    console.log(JSON.stringify(result));
    await delay(1000);
  }
  await fs.writeFile(`${output}.json`,JSON.stringify({target:target.id,results},null,2));
} finally { ws.close(); }
