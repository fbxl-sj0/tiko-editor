/* Project: omaGUI tests; File: check_browser_clipboard.cjs.
   Purpose: Check the compiled clipboard fixture with a real browser Clipboard API.
   Responsibilities: Private browser, loopback server, permissions and delayed reads.
   This file does not use an existing profile or send clipboard contents elsewhere. */
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const os = require('node:os');
const {spawn} = require('node:child_process');
const assert = require('node:assert/strict');
const folder = path.resolve(process.argv[2]);
const browser = process.env.OMAGUI_TEST_BROWSER || path.join(os.homedir(),
  'AppData/Local/ms-playwright/chromium-1228/chrome-win64/chrome.exe');
const profile = fs.mkdtempSync(path.join(folder, 'clipboard-browser-'));
const server = http.createServer((request, response) => {
  const leaf = new URL(request.url, 'http://localhost').pathname.slice(1) || 'index.html';
  if (!['index.html', 'index.js', 'index.wasm'].includes(leaf)) {response.writeHead(404).end();return;}
  response.setHeader('Content-Type', leaf.endsWith('.wasm') ? 'application/wasm' : leaf.endsWith('.js') ? 'text/javascript' : 'text/html');
  fs.createReadStream(path.join(folder, leaf)).pipe(response);
});
let child, session, serial = 0, buffer = '', checks = 0, savedClipboard;
const pending = new Map();
const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
function command(method, params = {}, global = false) {
  return new Promise((resolve, reject) => {
    const id = ++serial;
    const timer = setTimeout(() => {pending.delete(id);reject(new Error(method + ' timed out'));}, 20000);
    pending.set(id, {resolve, reject, timer});
    child.stdio[3].write(JSON.stringify({id, method, params, ...(!global && session ? {sessionId:session} : {})}) + '\0');
  });
}
async function evaluate(expression) {
  const result = await command('Runtime.evaluate', {expression, awaitPromise:true, returnByValue:true, userGesture:true});
  if (result.exceptionDetails) throw new Error(JSON.stringify(result.exceptionDetails));
  return result.result.value;
}
async function until(expression) {
  for (let attempt = 0; attempt < 200; ++attempt) {
    if (await evaluate(expression)) return;
    await pause(25);
  }
  throw new Error('Condition timed out: ' + expression + ' ' + JSON.stringify(await evaluate('({report:Module.clipboardReport,status:Module.omaGUIClipboard.status,prepared:Module.omaGUIClipboard.prepared,queue:Module.omaGUIClipboard.keys,active:document.activeElement.tagName})')));
}
async function mailbox(value, text = '') {
  await evaluate(`Module.clipboardAck=0;Module.clipboardValue=${JSON.stringify(text)};Module.clipboardCommand=${value}`);
  await until(`Module.clipboardAck===${value}`);
  return evaluate('Module.clipboardReport');
}
function equal(actual, expected) {assert.deepEqual(actual, expected);++checks;}
async function readDone() {
  for (let attempt = 0; attempt < 200; ++attempt) {
    const result = await mailbox(3);
    if (result.result !== 0) return result;
    await pause(10);
  }
  throw new Error('Read did not finish');
}
async function shortcut(key, code, virtual, holdMilliseconds = 90) {
  await command('Input.dispatchKeyEvent', {type:'keyDown',key:'Control',code:'ControlLeft',windowsVirtualKeyCode:17,modifiers:2});
  await command('Input.dispatchKeyEvent', {type:'keyDown',key,code,windowsVirtualKeyCode:virtual,modifiers:2});
  if (holdMilliseconds) await pause(holdMilliseconds);
  await command('Input.dispatchKeyEvent', {type:'keyUp',key,code,windowsVirtualKeyCode:virtual,modifiers:2});
  await command('Input.dispatchKeyEvent', {type:'keyUp',key:'Control',code:'ControlLeft',windowsVirtualKeyCode:17});
}
async function main() {
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const origin = 'http://127.0.0.1:' + server.address().port;
  child = spawn(browser, [...(process.argv.includes('--headful') ? [] : ['--headless=new']), '--remote-debugging-pipe', '--user-data-dir=' + profile,
    '--no-first-run', '--no-default-browser-check', '--disable-background-networking'],
    {stdio:['ignore','ignore','ignore','pipe','pipe'], windowsHide:true});
  child.stdio[4].on('data', chunk => {
    buffer += chunk.toString('utf8');
    if (buffer.length > 16 * 1024 * 1024) throw new Error('Oversized browser reply');
    let end;
    while ((end = buffer.indexOf('\0')) >= 0) {
      const item = JSON.parse(buffer.slice(0, end));buffer = buffer.slice(end + 1);
      const call = pending.get(item.id);if (!call) continue;
      pending.delete(item.id);clearTimeout(call.timer);
      if (item.error) call.reject(new Error(JSON.stringify(item.error)));else call.resolve(item.result);
    }
  });
  const {targetId} = await command('Target.createTarget', {url:'about:blank'}, true);
  session = (await command('Target.attachToTarget', {targetId, flatten:true}, true)).sessionId;
  await command('Page.bringToFront');
  await command('Emulation.setFocusEmulationEnabled', {enabled:true});
  await command('Browser.grantPermissions', {origin, permissions:['clipboardReadWrite', 'clipboardSanitizedWrite']}, true);
  await command('Page.navigate', {url:origin});
  await until('typeof Module!=="undefined"&&!!Module.clipboardReport');
  // Preserve the browser clipboard without logging its previous contents.
  savedClipboard = await evaluate('navigator.clipboard.readText()');
  await evaluate('window.nativeClipboard=navigator.clipboard');
  const text = 'quotes " \' ` ${neverRun()} \\ + café Ελληνικά 日本語 🙂\nsecond line';
  await mailbox(1, text);
  equal((await evaluate('navigator.clipboard.readText()')).replace(/\r\n/g,'\n'), text);
  await mailbox(18);equal(await evaluate('navigator.clipboard.readText()'), 'ab');
  await evaluate(`navigator.clipboard.writeText(${JSON.stringify('external 🙂\nvalue')})`);
  await mailbox(2);
  equal((await readDone()).cached.replace(/\r\n/g,'\n'), 'external 🙂\nvalue');
  await evaluate('navigator.clipboard.writeText("")');
  await mailbox(2);
  equal((await readDone()).cached, '');
  await mailbox(1, 'fallback');
  await evaluate('Object.defineProperty(navigator,"clipboard",{configurable:true,value:undefined})');
  equal((await mailbox(2)).cached, 'fallback');
  await evaluate('Object.defineProperty(navigator,"clipboard",{configurable:true,value:{readText:()=>Promise.reject(new Error("denied"))}})');
  await mailbox(2);
  const denied = await readDone();equal(denied.result, -1);equal(denied.cached, 'fallback');
  const delayed = 'Object.defineProperty(navigator,"clipboard",{configurable:true,value:{readText:()=>new Promise(resolve=>window.finishClipboardRead=resolve)}})';
  await evaluate(delayed);equal((await mailbox(2)).result, 0);
  await mailbox(4);await evaluate('finishClipboardRead("cancelled")');
  equal((await mailbox(3)).result, -1);
  equal((await mailbox(3)).cached, 'fallback');
  await mailbox(2);await mailbox(1, 'new copy');await evaluate('finishClipboardRead("old read")');
  equal((await mailbox(3)).cached, 'new copy');
  // Enforce a byte boundary without splitting the last UTF-8 character.
  await evaluate('Object.defineProperty(navigator,"clipboard",{configurable:true,value:{readText:()=>Promise.resolve("a".repeat(2097151)+"🙂")}})');
  await mailbox(2);equal((await readDone()).cached.length, 2097151);
  await evaluate('Object.defineProperty(navigator,"clipboard",{configurable:true,value:window.nativeClipboard})');
  await mailbox(7);await mailbox(10);equal(await evaluate('navigator.clipboard.readText()'), 'start');
  await evaluate('navigator.clipboard.writeText("pasted 🙂")');
  await mailbox(5);await until('Module.clipboardReport.editor==="pasted 🙂"');++checks;
  await mailbox(9);equal((await evaluate('Module.clipboardReport')).editor, 'start');
  await mailbox(7);await mailbox(11);await mailbox(5);equal((await evaluate('Module.clipboardReport')).editor, 'start');
  await mailbox(12);
  await mailbox(7);await mailbox(1, 'protected');
  equal((await mailbox(15)).result, 0);equal(await evaluate('navigator.clipboard.readText()'), 'protected');
  equal((await mailbox(16)).result, 0);equal((await evaluate('Module.clipboardReport')).editor, 'start');
  await evaluate(delayed);await mailbox(7);await mailbox(5);await mailbox(6);
  await evaluate('finishClipboardRead("wrong focus")');await pause(100);
  equal((await evaluate('Module.clipboardReport')).editor, 'start');
  await mailbox(7);await mailbox(5);await mailbox(8);await evaluate('finishClipboardRead("stale edit")');await pause(100);
  equal((await evaluate('Module.clipboardReport')).editor, 'changed');
  await mailbox(7);await mailbox(5);await mailbox(14);await evaluate('finishClipboardRead("stale selection")');await pause(100);
  equal((await evaluate('Module.clipboardReport')).editor, 'start');
  // A trusted keyboard event must start its read before the SDL/GUI frame.
  await evaluate('Object.defineProperty(navigator,"clipboard",{configurable:true,value:window.nativeClipboard})');
  await mailbox(7);await evaluate('navigator.clipboard.writeText("keyboard paste")');
  await evaluate('Module.canvas.tabIndex=0;Module.canvas.focus()');
  await command('Input.dispatchKeyEvent', {type:'keyDown', key:'Control', code:'ControlLeft', windowsVirtualKeyCode:17, modifiers:2});
  await command('Input.dispatchKeyEvent', {type:'keyDown', key:'v', code:'KeyV', windowsVirtualKeyCode:86, modifiers:2});
  await pause(90);
  await command('Input.dispatchKeyEvent', {type:'keyUp', key:'v', code:'KeyV', windowsVirtualKeyCode:86, modifiers:2});
  await command('Input.dispatchKeyEvent', {type:'keyUp', key:'Control', code:'ControlLeft', windowsVirtualKeyCode:17});
  await until('Module.clipboardReport.editor==="keyboard paste"');++checks;
  await mailbox(9);equal((await evaluate('Module.clipboardReport')).editor, 'start');
  await mailbox(7);await shortcut('c','KeyC',67);
  equal(await evaluate('navigator.clipboard.readText()'), 'start');
  equal((await evaluate('Module.clipboardReport')).editor, 'start');
  await shortcut('x','KeyX',88);await until('Module.clipboardReport.editor===""');++checks;
  await shortcut('v','KeyV',86);await until('Module.clipboardReport.editor==="start"');++checks;
  await mailbox(7);await evaluate('navigator.clipboard.writeText("fast paste")');
  await shortcut('v','KeyV',86,0);await until('Module.clipboardReport.editor==="fast paste"');++checks;
  await mailbox(7);await mailbox(17);await evaluate('navigator.clipboard.writeText("123456789")');
  await mailbox(5);await until('Module.clipboardReport.editor==="1234"');++checks;
  await mailbox(7);await mailbox(19);await evaluate(delayed);await mailbox(5);
  equal((await evaluate('Module.clipboardReport')).overrides, 0);
  await evaluate('finishClipboardRead("custom")');
  await until('Module.clipboardReport.editor==="override:custom"');++checks;
  equal((await evaluate('Module.clipboardReport')).overrides, 1);
  await evaluate('Object.defineProperty(navigator,"clipboard",{configurable:true,value:window.nativeClipboard})');
  await mailbox(1, 'host preserved');await mailbox(20);
  equal((await evaluate('Module.clipboardReport')).cached, '');
  equal(await evaluate('window.nativeClipboard.readText()'), 'host preserved');
  await mailbox(21);
  equal(await evaluate('Module.omaGUIClipboard.hostEnabled'), false);
  await mailbox(1, 'process-local only');
  equal((await evaluate('Module.clipboardReport')).cached, 'process-local only');
  equal(await evaluate('window.nativeClipboard.readText()'), 'host preserved');
  await mailbox(22);
  equal(await evaluate('Module.omaGUIClipboard.hostEnabled'), true);
  console.log(JSON.stringify({result:'WASM_CLIPBOARD_PASS',checks,browser:path.basename(browser)}));
}
main().catch(error => {console.error(error);process.exitCode=1;}).finally(async () => {
  if (savedClipboard !== undefined && session) {
    try {await evaluate(`window.nativeClipboard.writeText(${JSON.stringify(savedClipboard)})`);} catch (_) {}
  }
  if (child) {try {await command('Browser.close', {}, true);}catch (_) {child.kill();}}
  server.close();
  for (let attempt=0;attempt<20;++attempt) {
    try {fs.rmSync(profile,{recursive:true,force:true});break;}catch (_) {await pause(100);}
  }
});
/* end of check_browser_clipboard.cjs */
