import { build } from '../website/node_modules/esbuild/lib/main.js';
import { mkdir, writeFile, copyFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const website = path.join(root, 'apps/website');
const output = process.env.SNAPSLOT_UI_OUTPUT ? path.resolve(process.env.SNAPSLOT_UI_OUTPUT) : path.join(root, 'artifacts/native-ui');
await mkdir(path.join(output, 'assets'), { recursive: true });
await build({ entryPoints: [path.join(root, 'apps/native-ui/index.tsx')], outdir: output, entryNames: 'desktop', bundle: true, minify: true, platform: 'browser', target: ['chrome109', 'safari16.4'], jsx: 'automatic', alias: { react: path.join(website, 'node_modules/react'), 'react-dom': path.join(website, 'node_modules/react-dom') }, define: { 'process.env.NODE_ENV': '"production"', '__SNAPSLOT_APP_STORE__': process.env.SNAPSLOT_APP_STORE === '1' ? 'true' : 'false' }, loader: { '.woff2': 'file' }, assetNames: 'assets/[name]-[hash]', external: ['/brand/*','/desktop/*'] });
await copyFile(path.join(root, 'apps/native-ui/menus.json'), path.join(output, 'menus.json'));
await mkdir(path.join(output,'brand/current'),{recursive:true});
await copyFile(path.join(website,'public/brand/current/snapslot.png'),path.join(output,'brand/current/snapslot.png'));
// file:// native hosts resolve a relative CSS URL from the bundled UI directory.
const {readFile}=await import('node:fs/promises');
const nativeCSS=await readFile(path.join(output,'desktop.css'),'utf8');
await writeFile(path.join(output,'desktop.css'),nativeCSS.replaceAll('/brand/current/snapslot.png','brand/current/snapslot.png'));
for (const name of ['Inter-Tight-OFL.txt', 'Noto-Sans-SC-OFL.txt']) await copyFile(path.join(root, 'apps/website/assets/fonts', name), path.join(output, 'assets', name));
for (const name of ['react', 'react-dom']) await copyFile(path.join(website, 'node_modules', name, 'LICENSE'), path.join(output, 'assets', `${name}-LICENSE.txt`));
const policy = JSON.parse(await readFile(path.join(website, 'lib/privacy.json'), 'utf8'));
const escape = value => value.replace(/[&<>"']/g, char => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
await mkdir(path.join(output, 'privacy'), {recursive:true});
for (const [locale, copy] of Object.entries(policy)) {
  await writeFile(path.join(output, 'privacy', `${locale}.html`), `<!doctype html><html lang="${locale}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"><title>${escape(copy.title)}</title><style>html{color-scheme:dark}body{margin:0;background:#09090b;color:#f7f6f3;font:16px/1.75 -apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif}main{max-width:680px;margin:auto;padding:32px 28px}h1{font-size:28px;line-height:1.3}h2{font-size:18px;margin-top:28px}p{color:#d4d4d8;overflow-wrap:anywhere}::selection{background:#a6f022;color:#09090b}</style></head><body><main><h1>${escape(copy.title)}</h1><p>${escape(copy.intro)}</p>${copy.sections.map(([title,body])=>`<section><h2>${escape(title)}</h2><p>${escape(body)}</p></section>`).join('')}</main></body></html>`);
}
await writeFile(path.join(output, 'index.html'), `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self'; connect-src 'none'; object-src 'none'; base-uri 'none'"><title>RimNote</title><link rel="stylesheet" href="desktop.css"></head><body><div id="root"></div><script src="desktop.js"></script></body></html>`);
console.log(output);
