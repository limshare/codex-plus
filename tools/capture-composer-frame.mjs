import fs from 'node:fs';

const [port, id, outputPrefix] = process.argv.slice(2);
if (!port || !id || !outputPrefix) throw new Error('Usage: node tools/capture-composer-frame.mjs PORT TARGET_ID OUTPUT_PREFIX');
const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const target = targets.find(t => t.id === id && t.url === 'app://-/index.html');
if (!target) throw new Error('Exact main renderer target not found');
const socket = new WebSocket(target.webSocketDebuggerUrl);
const pending = new Map();
let sequence = 0;
socket.onmessage = event => {
  const message = JSON.parse(event.data);
  const entry = pending.get(message.id);
  if (!entry) return;
  clearTimeout(entry.timer);
  pending.delete(message.id);
  if (message.error) entry.reject(new Error(JSON.stringify(message.error)));
  else entry.resolve(message.result);
};
await new Promise((resolve, reject) => { socket.onopen = resolve; socket.onerror = reject; });
function send(method, params = {}) {
  return new Promise((resolve, reject) => {
    const id = ++sequence;
    const timer = setTimeout(() => { pending.delete(id); reject(new Error(`${method} timed out`)); }, 10000);
    pending.set(id, {resolve, reject, timer});
    socket.send(JSON.stringify({id, method, params}));
  });
}
try {
  const probe = await send('Runtime.evaluate', {returnByValue: true, expression: `(() => {
    const root=document.querySelector('[data-codex-composer-root]');
    if (!root || !window.__CODEX_PLUS_NEW_CHAT_BUTTON) throw new Error('Plus composer missing');
    const box=e=>{const r=e.getBoundingClientRect();return {x:r.x,y:r.y,width:r.width,height:r.height};};
    const host=[...root.children].find(e=>e.querySelector('[contenteditable=true]'));
    return {root:box(root),host:box(host),hostRadius:getComputedStyle(host).borderRadius,placement:root.dataset.composerPlacement,viewport:{width:innerWidth,height:innerHeight,dpr:devicePixelRatio}};
  })()`});
  if (probe.exceptionDetails) throw new Error(JSON.stringify(probe.exceptionDetails));
  const metrics=probe.result.value;
  const full=await send('Page.captureScreenshot',{format:'png',captureBeyondViewport:false});
  fs.writeFileSync(`${outputPrefix}-full.png`,Buffer.from(full.data,'base64'));
  const r=metrics.root;
  const crop=await send('Page.captureScreenshot',{format:'png',clip:{x:r.x-12,y:r.y-12,width:r.width+24,height:r.height+24,scale:1},captureBeyondViewport:true});
  fs.writeFileSync(`${outputPrefix}-detail.png`,Buffer.from(crop.data,'base64'));
  fs.writeFileSync(`${outputPrefix}-metrics.json`,JSON.stringify(metrics,null,2));
  console.log(JSON.stringify(metrics));
} finally { socket.close(); }
