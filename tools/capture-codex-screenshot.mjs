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
const response = new Promise((resolve, reject) => {
  socket.addEventListener('message', (event) => {
    const value = JSON.parse(event.data);
    if (value.id === 1) resolve(value);
  });
  socket.addEventListener('error', reject, { once: true });
});
socket.send(JSON.stringify({ id: 1, method: 'Page.captureScreenshot', params: { format: 'png', fromSurface: true } }));
const result = await response;
if (!result.result?.data) throw new Error('DevTools did not return screenshot data');
fs.writeFileSync(outputPath, Buffer.from(result.result.data, 'base64'));
socket.close();
console.log(outputPath);
