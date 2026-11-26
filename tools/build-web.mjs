// node tools/build-web.mjs --godot /path/to/godot --runtime /path/to/exported/runtime
// Optional: --pack existing.pck --output Lindehavn.html --web-dir web
import { spawnSync } from 'node:child_process';
import { copyFile, mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { gzipSync } from 'node:zlib';

const { values } = parseArgs({
  options: Object.fromEntries(['godot', 'runtime', 'pack', 'output', 'web-dir']
    .map(key => [key, { type: 'string' }]))
});
const toolDir = path.dirname(fileURLToPath(import.meta.url));
const project = path.dirname(toolDir);
const workspace = path.dirname(project);
const standardDir = values['web-dir'] && path.resolve(values['web-dir']);
const output = path.resolve(values.output || path.join(workspace, 'Lindehavn.html'));
const nativeGodot = path.join(process.env.USERPROFILE || '', 'Downloads',
  'Godot_v4.7.2-stable_win64.exe', 'Godot_v4.7.2-stable_win64_console.exe');
const godot = values.godot || process.env.GODOT || (existsSync(nativeGodot) ? nativeGodot : 'godot');
const localWeb = path.join(project, 'web');
const defaultRuntime = existsSync(path.join(localWeb, 'index.wasm')) ? localWeb : undefined;
const runtime = values.runtime ? path.resolve(values.runtime) : defaultRuntime;
if (!runtime) throw new Error('Oppgi --runtime med en mappe som inneholder en Godot 4.7.2 Web-eksport uten tråder.');

const work = await mkdtemp(path.join(tmpdir(), 'lindehavn-export-'));
const packPath = values.pack ? path.resolve(values.pack) : path.join(work, 'index.pck');
const assets = {
  wasm: 'index.wasm',
  audio: 'index.audio.worklet.js',
  position: 'index.audio.position.worklet.js'
};

function runGodot(args) {
  const result = spawnSync(godot, ['--headless', '--path', project, '--log-file', path.join(work, 'godot.log'), ...args],
    {stdio: 'inherit', windowsHide: true});
  if (result.error) throw result.error;
  if (result.status !== 0) throw new Error('Godot avsluttet med status ' + result.status);
}

function substitute(haystack, key, value) {
  if (!haystack.includes(key)) throw new Error('Mangler forventet plassholder: ' + key);
  return haystack.replaceAll(key, () => value);
}

function html(template, crest, embedded, engine, start) {
  return [['{{CREST}}', crest], ['{{ASSETS}}', embedded], ['{{ENGINE}}', engine], ['{{START}}', start]]
    .reduce((page, [token, data]) => substitute(page, token, data), template);
}

function embeddedAsset(id, data) {
  const zipped = gzipSync(data, {level: 9});
  return '<script type="application/octet-stream" id="' + id + '">' + zipped.toString('base64') + '</script>';
}

try {
  if (!values.pack) {
    runGodot(['--import']);
    runGodot(['--export-pack', 'Web', packPath]);
  }
  const [template, crest, engineSource, pack, wasm, audio, position] = await Promise.all([
    readFile(path.join(toolDir, 'player.html'), 'utf8'),
    readFile(path.join(project, 'art', 'crest.svg'), 'base64'),
    readFile(path.join(runtime, 'index.js'), 'utf8'),
    readFile(packPath),
    ...Object.values(assets).map(filename => readFile(path.join(runtime, filename)))
  ]);
  // File URLs cannot fetch adjacent files. Supply the embedded engine and
  // worklets while retaining Godot's normal initialization and IndexedDB mount.
  let localEngine = substitute(engineSource, 'preloader.loadPromise(`${loadPath}.wasm`,', 'preloader.loadPromise(window.lindehavnAssets.wasm,');
  for (const [id, suffix] of [['audio', 'audio.worklet.js'], ['position', 'audio.position.worklet.js']]) {
    localEngine = substitute(localEngine, 'return `${loadPath}.' + suffix + '`;', 'return window.lindehavnAssets.' + id + ';');
  }
  // A local file is a secure context, but cannot register a service worker.
  localEngine = substitute(localEngine, 'if("serviceWorker"in navigator){try{const cb=',
    'if(location.protocol!=="file:"&&"serviceWorker"in navigator){try{const cb=');
  const scripts = [embeddedAsset('wasm', wasm), embeddedAsset('pack', pack)].join('\n');
  const startLocal = `
    if (!window.DecompressionStream) throw new Error('Oppdater nettleseren for å åpne spillfilen.');
    moveProgress(12, 'Pakker ut landsbyen …');
    const [wasm, pack] = await Promise.all(['wasm', 'pack'].map(unpack));
    window.lindehavnAssets = {wasm: URL.createObjectURL(new Blob([wasm], {type:'application/wasm'})),
      audio: 'data:text/javascript;base64,${audio.toString('base64')}',
      position: 'data:text/javascript;base64,${position.toString('base64')}'};
    moveProgress(48, 'Starter spillmotoren …');
    await Promise.all([engine.init('index'), engine.preloadFile(pack, 'index.pck')]);
    URL.revokeObjectURL(window.lindehavnAssets.wasm);
    moveProgress(88, 'Åpner Lindehavn …');
    await engine.start({args: ['--main-pack', 'index.pck']});`;
  const engineTag = '<script>' + localEngine.replace(/<\/script/gi, '<\\/script') + '</script>';
  const page = html(template, crest, scripts, engineTag, startLocal);
  await mkdir(path.dirname(output), {recursive: true});
  await writeFile(output, page);
  console.log(output + ' (' + (Buffer.byteLength(page)/1048576).toFixed(1) + ' MiB)');

  if (standardDir) {
    await mkdir(standardDir, {recursive: true});
    const startWeb = `
      await engine.startGame({fileSizes: {'index.wasm': ${wasm.length}, 'index.pck': ${pack.length}},
        onProgress(current, total) { if (total > 0) moveProgress(Math.min(96, 96 * current / total)); }});`;
    await writeFile(path.join(standardDir, 'index.html'), html(template, crest, '', '<script src="index.js"></script>', startWeb));
    await writeFile(path.join(standardDir, 'index.pck'), pack);
    if (path.resolve(runtime) !== standardDir) {
      for (const name of ['index.js', ...Object.values(assets)]) {
        await copyFile(path.join(runtime, name), path.join(standardDir, name));
      }
    }
  }
} finally {
  await rm(work, {recursive: true, force: true});
}
