import fs from 'node:fs';
const [, , port, targetId, outputPath] = process.argv;
const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const target = targets.find((item) => item.id === targetId);
const socket = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((resolve, reject) => { socket.addEventListener('open', resolve, { once: true }); socket.addEventListener('error', reject, { once: true }); });
let nextId = 1;
const call = (method, params) => new Promise((resolve, reject) => {
  const id = nextId++;
  const onMessage = (event) => { const value = JSON.parse(event.data); if (value.id !== id) return; socket.removeEventListener('message', onMessage); value.error ? reject(new Error(value.error.message)) : resolve(value); };
  socket.addEventListener('message', onMessage); socket.send(JSON.stringify({ id, method, params }));
});
const shot = await call('Page.captureScreenshot', { format: 'png', fromSurface: true, clip: { x: 0, y: 360, width: 780, height: 600, scale: 1 } });
fs.writeFileSync(outputPath, Buffer.from(shot.result.data, 'base64'));
socket.close();
console.log(outputPath);
