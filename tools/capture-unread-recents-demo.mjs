import fs from 'node:fs';

const [, , port, targetId, outputPath] = process.argv;
const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const target = targets.find((item) => item.id === targetId);
if (!target) throw new Error(`DevTools target not found: ${targetId}`);
const socket = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((resolve, reject) => {
  socket.addEventListener('open', resolve, { once: true });
  socket.addEventListener('error', reject, { once: true });
});
let nextId = 1;
const call = (method, params) => new Promise((resolve, reject) => {
  const id = nextId++;
  const onMessage = (event) => {
    const value = JSON.parse(event.data);
    if (value.id !== id) return;
    socket.removeEventListener('message', onMessage);
    if (value.error) reject(new Error(value.error.message)); else resolve(value);
  };
  socket.addEventListener('message', onMessage);
  socket.send(JSON.stringify({ id, method, params }));
});
await call('Runtime.evaluate', { awaitPromise: true, expression: `(()=>{
  const row = Array.from(document.querySelectorAll('[data-codex-plus-sidebar-synthetic-row="threads"]'))
    .find((candidate) => (candidate.innerText || '').includes('Locate top bar menu items'));
  const button = row?.querySelector('[role="button"]');
  if (!button) return 'row-not-visible';
  const indicator = document.createElement('div');
  indicator.dataset.codexPlusThreadUnreadIndicator = 'true';
  indicator.setAttribute('aria-hidden', 'true');
  indicator.style.cssText = 'position:absolute;right:12px;top:0;height:100%;min-width:52px;display:flex;align-items:center;justify-content:flex-end;padding-right:4px;z-index:10;pointer-events:none';
  const dot = document.createElement('span');
  dot.style.cssText = 'display:block;width:10px;height:10px;border-radius:9999px;background:var(--vscode-textLink-foreground,#3794ff)';
  indicator.appendChild(dot);
  button.style.position = 'relative';
  button.appendChild(indicator);
  return 'demo-indicator-added';
})()` , returnByValue: true });
await new Promise((resolve) => setTimeout(resolve, 100));
const shot = await call('Page.captureScreenshot', { format: 'png', fromSurface: true });
fs.writeFileSync(outputPath, Buffer.from(shot.result.data, 'base64'));
socket.close();
console.log(outputPath);
