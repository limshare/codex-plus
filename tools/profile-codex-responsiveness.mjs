// Profile only an explicitly selected, agent-owned desktop CDP port.
// Text is typed into an empty composer and cleared; it is never submitted.
import fs from 'node:fs/promises';
const [port, output = 'scratch/responsiveness', mode = 'typing'] = process.argv.slice(2);
if (!/^\d+$/.test(port || '')) throw new Error('An explicit CDP port is required');
if (!['typing', 'idle'].includes(mode)) throw new Error('Mode must be typing or idle');
const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const target = targets.find(t => t.type === 'page' && t.url === 'app://-/index.html');
if (!target) throw new Error('Exact main app target missing');
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((resolve, reject) => { ws.onopen = resolve; ws.onerror = reject; });
let id = 0;
const pending = new Map();
ws.onmessage = event => {
  const message = JSON.parse(event.data);
  if (!message.id) return;
  const entry = pending.get(message.id);
  if (!entry) return;
  pending.delete(message.id);
  clearTimeout(entry.timer);
  if (message.error) entry.reject(new Error(JSON.stringify(message.error)));
  else entry.resolve(message.result);
};
function cdp(method, params = {}) {
  return new Promise((resolve, reject) => {
    const key = ++id;
    const timer = setTimeout(() => {
      pending.delete(key);
      reject(new Error(`CDP command timed out: ${method}`));
    }, 20000);
    timer.unref();
    pending.set(key, { resolve, reject, timer });
    ws.send(JSON.stringify({ id: key, method, params }));
  });
}
async function evaluate(expression) {
  const result = await cdp('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
  if (result.exceptionDetails) throw new Error(JSON.stringify(result.exceptionDetails));
  return result.result.value;
}
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
try {
  const initial = await evaluate(`(() => {
    if (document.visibilityState !== 'visible') throw Error('Restore the agent-owned native window before profiling');
    if (${JSON.stringify(mode)} === 'typing') {
      const editor = document.querySelector('.ProseMirror[contenteditable="true"]');
      if (!editor || editor.textContent.trim()) throw Error('Requires an empty composer');
      editor.focus();
    }
    window.__responsivenessLongTasks = [];
    window.__responsivenessObserver = new PerformanceObserver(list => window.__responsivenessLongTasks.push(...list.getEntries().map(e => e.duration)));
    window.__responsivenessObserver.observe({type:'longtask'});
    return {nodes:document.querySelectorAll('*').length,title:document.title,url:location.href,visibility:document.visibilityState};
  })()`);
  await cdp('Performance.enable');
  await cdp('Profiler.enable');
  await cdp('Profiler.setSamplingInterval', { interval: 500 });
  const before = await cdp('Performance.getMetrics');
  await cdp('Profiler.start');
  const latencies = [];
  if (mode === 'idle') await delay(8000);
  else {
    for (const char of 'Responsiveness check שלום בדיקת הקלדה '.repeat(3)) {
      const start = performance.now();
      await cdp('Input.insertText', { text: char });
      latencies.push(performance.now() - start);
      await delay(35);
    }
    await delay(600);
  }
  const { profile } = await cdp('Profiler.stop');
  const after = await cdp('Performance.getMetrics');
  const longTasks = await evaluate('window.__responsivenessObserver.disconnect(); window.__responsivenessLongTasks');
  const metrics = Object.fromEntries(after.metrics.map(m => [m.name, m.value - (before.metrics.find(b => b.name === m.name)?.value || 0)]));
  const sorted = [...latencies].sort((a,b) => a-b);
  const samples = new Map();
  for (let i = 0; i < (profile.samples || []).length; i++) {
    const nodeId = profile.samples[i];
    samples.set(nodeId, (samples.get(nodeId) || 0) + profile.timeDeltas[i]);
  }
  const hotspots = profile.nodes.map(n => ({name:n.callFrame.functionName,url:n.callFrame.url,script:n.callFrame.scriptId,line:n.callFrame.lineNumber + 1,ms:(samples.get(n.id)||0)/1000})).sort((a,b)=>b.ms-a.ms).slice(0,35);
  const slowest = latencies.map((ms,index)=>({index,ms})).sort((a,b)=>b.ms-a.ms).slice(0,5);
  const result = {mode,target:target.id,initial,latency:{count:sorted.length,p50:sorted[Math.floor(sorted.length*.5)],p95:sorted[Math.floor(sorted.length*.95)],max:sorted.at(-1),slowest},metrics,longTasks,hotspots};
  await fs.writeFile(`${output}.cpuprofile`, JSON.stringify(profile));
  await fs.writeFile(`${output}.json`, JSON.stringify(result,null,2));
  console.log(JSON.stringify(result,null,2));
  if (mode !== 'idle') {
    await cdp('Input.dispatchKeyEvent', {type:'keyDown',key:'a',code:'KeyA',windowsVirtualKeyCode:65,modifiers:2});
    await cdp('Input.dispatchKeyEvent', {type:'keyUp',key:'a',code:'KeyA',windowsVirtualKeyCode:65,modifiers:2});
    await cdp('Input.dispatchKeyEvent', {type:'keyDown',key:'Backspace',code:'Backspace',windowsVirtualKeyCode:8});
    await cdp('Input.dispatchKeyEvent', {type:'keyUp',key:'Backspace',code:'Backspace',windowsVirtualKeyCode:8});
  }
} finally { ws.close(); }
