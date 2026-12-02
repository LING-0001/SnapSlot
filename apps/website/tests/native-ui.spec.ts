import { test, expect, type Page } from "@playwright/test";
import { pathToFileURL } from "node:url";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
const origin=process.env.SNAPSLOT_TEST_URL || "http://127.0.0.1:3000";
const root = path.resolve(__dirname, "../../..");
const entry = pathToFileURL(process.env.SNAPSLOT_UI_ENTRY || path.join(root, "artifacts/native-ui/index.html")).href;
const output = process.env.SNAPSLOT_QA_OUTPUT || path.join(root, "artifacts/qa/native-ui");
let storeOutput: string;
test.beforeAll(() => {
  if (!process.env.SNAPSLOT_UI_ENTRY) execFileSync(process.execPath, [path.join(root, "apps/native-ui/build.mjs")], { stdio: "pipe" });
  storeOutput = mkdtempSync(path.join(tmpdir(), 'rimnote-store-ui-'));
  execFileSync(process.execPath, [path.join(root, "apps/native-ui/build.mjs")], {stdio: 'pipe', env: {...process.env, SNAPSLOT_APP_STORE: '1', SNAPSLOT_UI_OUTPUT: storeOutput}});
});
test.afterAll(() => { if (storeOutput) rmSync(storeOutput, {recursive: true, force: true}); });
async function host(page: Page, mode = "rail", count = 8, platform: "macos" | "windows" = "macos", store = false) {
  await page.addInitScript(({ count, platform }) => {
    const w = window as any;
    w.commands = [];
    w.state = { type: "state", items: Array.from({ length: count }, (_, i) => ({ id: `note-${i}`, kind: "text", title: `Note ${i}`, text: `周五前：\n· 定下图标\n· 更新截图\n· 发给设计组看\n${i}` })), expanded: true, arming: false, pinned: false, appearance: "glass", count, locale: "zh-Hans", reducedMotion: false, platform, version: "1.1.3" };
    w.preferences = { collectImages: true, textShortcut: { key: "KeyT", control: true, alt: true, shift: false, meta: false }, openShortcut: { key: "Space", control: true, alt: true, shift: false, meta: false }, launchAtLogin: false, showInDock: true };
    w.shortcutChanges = [];
    w.emit = (message: any) => platform === "windows" ? w.hostListener({ data: message }) : w.snapslotReceive(message);
    const postMessage = (command: any) => {
      w.commands.push(command);
      if (["surfaces", "moveWindow", "drag", "close", "beginCompose", "endCompose", "moveFloat", "resizeFloat", "setFloatOpacity", "closeFloat", "openUrl", "copyText"].includes(command.type)) return;
      if (command.type === "beginShortcutRecording") { if (!w.deferRecordingReady) w.emit({ type: "recordingReady" }); return; }
      if (["endShortcutRecording", "resizePreferences", "minimizePreferences"].includes(command.type)) return;
      if (command.type === "setAppearance") w.state.appearance = command.value;
      if (command.type === "setLocale") w.state.locale = command.value;
      if (command.type === "pin") { w.state.pinned = true; w.state.expanded = true; }
      if (command.type === "unpin" || command.type === "collapse") { w.state.pinned = false; w.state.expanded = false; }
      if (command.type === "clearNotes") { w.state.items = []; w.state.count = 0; }
      if (command.type === "remove") { w.state.items = w.state.items.filter((item: any) => item.id !== command.id); w.state.count = w.state.items.length; }
      if (command.type === "createText") { const id = `note-created-${w.state.items.length}`; w.state.items.push({ id, kind: "text", title: command.text.slice(0, 20), text: command.text }); w.state.count = w.state.items.length; }
      if (command.type === "updateText") { w.state.items = w.state.items.map((item: any) => item.id === command.id ? { ...item, text: command.text, title: command.text.slice(0, 20) } : item); }
      if (command.type === "savePreferences") { w.preferences = command.value; if (command.editingShortcut) w.shortcutChanges = w.shortcutChanges.filter((change: any) => change.target !== command.editingShortcut); }
      w.emit(w.state); w.emit({ type: "preferences", value: w.preferences, platform, shortcutChanges: w.shortcutChanges, version: "1.1.3" });
      if (command.type === "copy") w.emit({ type: "copied", id: command.id });
    };
    if (platform === "windows") w.chrome = { ...w.chrome, webview: { postMessage, addEventListener: (_: string, listener: any) => { w.hostListener = listener; }, removeEventListener: () => {} } };
    else w.webkit = { messageHandlers: { snapslot: { postMessage } } };
  }, { count, platform });
  await page.goto((store ? pathToFileURL(path.join(storeOutput, 'index.html')).href : entry) + (mode === "rail" ? "" : `?mode=${mode}`));
  await expect(page.locator("main")).toHaveAttribute("data-skin", "glass");
  await page.evaluate(() => document.fonts.ready);
  await page.waitForFunction(() => document.getAnimations().every(animation => animation.playState !== "running"));
}
const focused = (page: Page) => page.locator("[data-focus=true]");

test('Mac App Store settings keep editable shortcuts, localized privacy and no external updater', async ({page}) => {
  await page.setViewportSize({width: 440, height: 780});
  const requests: string[] = [];
  page.on('request', request => {if (/^https?:/.test(request.url())) requests.push(request.url());});
  await host(page, 'preferences', 3, 'macos', true);
  const copy = {
    'zh-Hans': ['收取已复制文字', '隐私政策'], 'zh-Hant': ['收取已複製文字', '隱私政策'],
    en: ['Collect copied text', 'Privacy policy'], ja: ['コピーしたテキストを収集', 'プライバシーポリシー'],
    ko: ['복사한 텍스트 수집', '개인정보 처리방침'], es: ['Recoger texto copiado', 'Política de privacidad'],
  };
  for (const [locale, [label, privacy]] of Object.entries(copy)) {
    await page.evaluate(locale => {const w=window as any;w.state.locale=locale;w.emit(w.state);}, locale);
    await expect(page.locator('[data-shortcut-row=text]')).toContainText(label);
    await expect(page.locator('[data-update-row]')).toHaveCount(0);
    await expect(page.locator('.native-collection-hint')).toBeVisible();
    const policy = page.getByRole('button', {name: privacy, exact: true});
    await policy.click();
    expect(await page.evaluate(() => (window as any).commands.at(-1).type)).toBe('openPrivacy');
    const overflow = await page.locator('.native-window').evaluate(element => element.scrollWidth > element.clientWidth + 1);
    expect(overflow).toBe(false);
    if (locale === 'zh-Hans') await page.screenshot({path: path.join(output, 'macos-app-store-settings.png')});
  }
  await page.locator('[data-shortcut-row=text] button').click();
  await page.keyboard.press('Control+Alt+Shift+k');
  expect(await page.evaluate(() => (window as any).commands.some((command: any) => command.type === 'savePreferences' && command.value.textShortcut.key === 'KeyK'))).toBe(true);
  expect(await page.evaluate(() => (window as any).commands.some((command: any) => command.type === 'checkUpdates'))).toBe(false);
  expect(requests).toEqual([]);
});

test('bundled privacy policy is readable offline in all six languages', async ({page}) => {
  for (const locale of ['en', 'zh-Hans', 'zh-Hant', 'ja', 'ko', 'es']) {
    await page.goto(pathToFileURL(path.join(storeOutput, 'privacy', `${locale}.html`)).href);
    await expect(page.locator('html')).toHaveAttribute('lang', locale);
    await expect(page.getByRole('heading', {level: 1})).toBeVisible();
    await expect(page.locator('section')).toHaveCount(5);
    await expect(page.locator('body')).toContainText('e1347605313@gmail.com');
    expect(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth)).toBe(false);
  }
});

for(const platform of ['macos','windows'] as const){
 test(`${platform}: quiet note index follows selection, arrivals and deletion without covering notes`,async({page})=>{
  await page.setViewportSize({width:1280,height:360});
  await host(page,'rail',8,platform);
  const index=page.locator('[data-note-index]');
  await expect(index).toBeVisible();
  await expect(index).toHaveText('8 / 8');
  await focused(page).focus();await page.keyboard.press('ArrowRight');
  await expect(index).toHaveText('8 / 8');
  await page.keyboard.press('ArrowLeft');
  await expect(index).toHaveText('7 / 8');
  await expect(index).toHaveCSS('pointer-events','none');
  await expect.poll(async()=>{
   const card=await focused(page).boundingBox(),position=await index.boundingBox();
   return !!card&&!!position&&position.y>=card.y+card.height+4;
  }).toBe(true);
  expect((await index.boundingBox())!.height).toBeLessThanOrEqual(17);
  await page.screenshot({path:path.join(output,`${platform}-note-index.png`),clip:{x:410,y:0,width:460,height:180}});
  await page.evaluate(()=>{const w=window as any;w.state.items.push({id:'new-arrival',kind:'text',text:'New note'});w.state.count=9;w.emit(w.state)});
  await expect(index).toHaveText('9 / 9');
  await focused(page).focus();await page.keyboard.press('Delete');
  await expect(index).toHaveText('8 / 8');
  await page.evaluate(()=>{const w=window as any;w.state.items=w.state.items.slice(0,1);w.state.count=1;w.emit(w.state)});
  await expect(index).toHaveCount(0);
  await page.evaluate(()=>{const w=window as any;w.state.items=[];w.state.count=0;w.emit(w.state)});
  await expect(index).toHaveCount(0);
 });
}

test("fan shares website materials and animation while fitting the native host", async ({ page, context }) => {
  await page.setViewportSize({ width: 1280, height: 360 });
  await host(page);
  const reference = await context.newPage();
  await reference.addInitScript(() => Object.defineProperty(navigator, "platform", { get: () => "MacIntel" }));
  await reference.goto(origin+"/zh-Hans/");
  await reference.evaluate(() => document.fonts.ready);
  await reference.getByRole('button',{name:'macOS',exact:true}).click();await reference.keyboard.press('Control+Alt+Space');await expect(reference.locator('#stage [role=list]')).toHaveCSS('transform','none');
  const properties = (node: Element) => {
    const style = getComputedStyle(node), arm = getComputedStyle(node.closest("[role=listitem]")!), card = getComputedStyle(node.parentElement!);
    return { radius: style.borderRadius, padding: style.padding, background: style.backgroundColor, color: style.color, shadow: style.boxShadow, blur: style.backdropFilter, faceTransition: style.transitionDuration, armTransition: arm.transitionDuration, cardAnimation: card.animationDuration, dialTransition: getComputedStyle(node.closest("[role=list]")!).transitionDuration };
  };
  expect(await focused(page).evaluate(properties)).toEqual(await reference.locator("[data-focus=true]").evaluate(properties));
  await expect(page.locator("[data-arm][aria-hidden=false]")).toHaveCount(3);
  expect(await page.locator("[data-arm][aria-hidden=false] [data-note]").evaluateAll(nodes => nodes.every(node => node.getBoundingClientRect().bottom < innerHeight - 20))).toBe(true);
  await page.screenshot({ path: path.join(output, "fan.png"), omitBackground: true });
});

test("wheel navigation and incremental native updates preserve the selected card", async ({ page }) => {
  await host(page, "rail", 30);
  await expect(focused(page)).toHaveAttribute("data-index", "29");
  await page.mouse.move(640, 100); await page.mouse.wheel(0, -40);
  await expect(focused(page)).toHaveAttribute("data-index", "28");
  await focused(page).press("ArrowLeft"); await expect(focused(page)).toHaveAttribute("data-index", "27");
  await page.evaluate(() => { const w = window as any; w.snapslotReceive({ ...w.state, items: w.state.items.map(({ id, kind, title }: any) => ({ id, kind, title })) }); });
  await expect(focused(page)).toHaveAttribute("data-index", "27");
  await expect(focused(page)).toContainText("定下图标");
  await focused(page).press("Delete"); await expect(page.locator("[data-arm]")).toHaveCount(29);
  await expect(focused(page)).toHaveAttribute("data-index", "26");
  await expect(focused(page)).toBeFocused();
});

test("click copies, shows the website feedback and native drag does not copy", async ({ page }) => {
  await host(page);
  await focused(page).click();
  await expect(page.locator("[data-arm]").last().getByText("已复制", { exact: true })).toHaveCSS("opacity", "1");
  expect(await page.evaluate(() => (window as any).commands.filter((c: any) => c.type === "copy"))).toEqual([{ type: "copy", id: "note-7" }]);
  const box = (await focused(page).boundingBox())!;
  await page.mouse.move(box.x + 60, box.y + 60); await page.mouse.down(); await page.waitForTimeout(180); await page.mouse.move(box.x + 80, box.y + 65); await page.mouse.up();
  expect(await page.evaluate(() => (window as any).commands.filter((c: any) => c.type === "drag"))).toEqual([{ type: "drag", id: "note-7" }]);
  expect(await page.evaluate(() => (window as any).commands.filter((c: any) => c.type === "copy"))).toHaveLength(1);
});

test("native pointer feedback reveals the same hover controls without activation", async ({ page }) => {
  await host(page);
  const box = (await focused(page).boundingBox())!;
  await page.mouse.move(0, 650);
  await page.evaluate(({ x, y }) => (window as any).snapslotReceive({ type: "pointer", x, y }), { x: box.x + box.width / 2, y: box.y + box.height / 2 });
  await expect(page.locator(".host-hover")).toHaveCount(1);
  await expect(page.locator(".host-hover button").last()).toHaveCSS("opacity", "1");
  await expect(page.locator(".host-hover .native-float-btn")).toHaveCSS("opacity", "1");
  await expect(page.locator(".host-hover .native-enlarge-btn")).toHaveCSS("opacity", "1");
  expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === "copy"))).toBe(false);
});

test("settings match the website and persist changes through native commands", async ({ page, context }) => {
  await page.setViewportSize({ width: 420, height: 680 }); await host(page, "preferences", 30);
  await expect(page.getByRole("dialog")).toHaveCSS("width", "420px");
  await expect(page.getByRole("switch")).toHaveCount(4);
  await page.getByRole("button", { name: "清空全部", exact: true }).scrollIntoViewIfNeeded();
  await expect(page.getByRole("button", { name: "清空全部", exact: true })).toBeInViewport({ ratio: 1 });
  const reference = await context.newPage(); await reference.setViewportSize({ width: 1280, height: 1000 });
  await reference.addInitScript(() => Object.defineProperty(navigator, "platform", { get: () => "MacIntel" }));
  await reference.goto(origin+"/zh-Hans/");
  await reference.locator("[data-coach=tray]").click(); await reference.getByRole("menuitem", { name: "设置…", exact: true }).click();
  await reference.evaluate(() => document.fonts.ready);
  const rowStyle = (node: Element) => { const s = getComputedStyle(node); return [s.padding, s.backgroundColor, s.borderRadius, s.gap]; };
  expect(await page.getByRole("switch").first().locator("..").evaluate(rowStyle)).toEqual(await reference.getByRole("switch").first().locator("..").evaluate(rowStyle));
  await page.getByRole("button", { name: "纸白", exact: true }).click(); await expect(page.locator("main")).toHaveAttribute("data-skin", "paper");
  await page.getByRole("button", { name: "石墨", exact: true }).click(); await expect(page.locator("main")).toHaveAttribute("data-skin", "graphite");
  await page.getByRole("switch", { name: "自动收取剪贴板图片", exact: true }).click(); await expect(page.getByRole("switch", { name: "自动收取剪贴板图片", exact: true })).toHaveAttribute("aria-checked", "false");
  await page.getByRole("switch", { name: "固定便签", exact: true }).click(); await expect(page.getByRole("switch", { name: "固定便签", exact: true })).toHaveAttribute("aria-checked", "true");
  await page.getByRole("switch", { name: "开机自启", exact: true }).click(); await expect(page.getByRole("switch", { name: "开机自启", exact: true })).toHaveAttribute("aria-checked", "true");
  await page.getByRole("switch", { name: "在程序坞显示图标", exact: true }).click(); await expect(page.getByRole("switch", { name: "在程序坞显示图标", exact: true })).toHaveAttribute("aria-checked", "false");
  await page.screenshot({ path: path.join(output, "settings.png"), omitBackground: true });
  await page.getByRole("button", { name: "清空全部", exact: true }).click(); await expect(page.getByRole("button", { name: "清空全部", exact: true })).toBeDisabled();
  await page.getByRole("combobox").selectOption("en"); await expect(page.getByRole("dialog")).toHaveAttribute("aria-label", "RimNote Settings");
});

test("tray matches the four website menu actions", async ({ page }) => {
  await page.setViewportSize({ width: 244, height: 140 }); await host(page, "tray");
  await expect(page.getByRole("menuitem")).toHaveCount(2); await expect(page.getByRole("menuitemcheckbox")).toHaveCount(2);
  await expect(page.getByRole("menu")).toHaveCSS("border-radius", "12px");
  await expect(page.getByRole("menuitemcheckbox").last()).toBeInViewport({ ratio: 1 });
  await page.screenshot({ path: path.join(output, "menu.png"), omitBackground: true });
  await page.getByRole("menuitemcheckbox", { name: "固定便签", exact: true }).click();
  expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === "pin"))).toBe(true);
});

test("tray hover highlights each row, including native pointer updates from an inactive window", async ({ page }) => {
  await page.setViewportSize({ width: 244, height: 140 }); await host(page, "tray");
  const rows = page.locator(".native-menu button");
  for (let index = 0; index < 4; index++) {
    const row = rows.nth(index);
    await row.hover();
    await expect(row).toHaveCSS("background-color", "rgba(166, 240, 34, 0.14)");
    await expect(row).toHaveCSS("color", "rgb(166, 240, 34)");
    await expect(row.locator("span")).toHaveCSS("color", "rgb(166, 240, 34)");
    await page.mouse.move(0, 0);
    const box = (await row.boundingBox())!;
    await page.evaluate(({ x, y }) => (window as any).snapslotReceive({ type: "pointer", x, y }), { x: box.x + 30, y: box.y + box.height / 2 });
    await expect(page.locator(".native-menu .host-hover")).toHaveCount(1);
    await expect(row).toHaveCSS("background-color", "rgba(166, 240, 34, 0.14)");
    await expect(row.locator("span")).toHaveCSS("color", "rgb(166, 240, 34)");
  }
  await page.screenshot({ path: path.join(output, "menu-hover.png"), omitBackground: true });
  await page.evaluate(() => (window as any).snapslotReceive({ type: "pointer", x: null, y: null }));
  await expect(page.locator(".native-menu .host-hover")).toHaveCount(0);
  await expect(rows.last()).toHaveCSS("background-color", "rgba(0, 0, 0, 0)");
});

test("arrivals animate, reduced motion disables animation, collapsed cards cannot receive input", async ({ page }) => {
  await host(page, "rail", 1);
  await page.evaluate(() => { const w = window as any; w.state.items.push({ id: "new", kind: "text", title: "New", text: "New note" }); w.state.count = 2; w.snapslotReceive(w.state); });
  await expect(focused(page)).toHaveAttribute("data-note", "new");
  await expect(focused(page).locator("..")).toHaveCSS("animation-duration", "0.52s");
  await page.evaluate(() => { const w = window as any; w.state.reducedMotion = true; w.snapslotReceive(w.state); });
  await expect(focused(page).locator("..")).toHaveCSS("animation-name", "none");
  await focused(page).press("Escape");
  await expect(page.locator("[role=list]")).toHaveAttribute("inert", "");
});

for (const platform of ["macos", "windows"] as const) {
test(`${platform}: a new image never replays its entrance or flashes when its fresh marker expires`, async ({ page }) => {
  await host(page, "rail", 1, platform);
  await page.evaluate(() => {
    const w = window as any; w.arrivalStarts = []; w.arrivalOpacity = [];
    document.addEventListener("animationstart", event => { const e = event as AnimationEvent; if ((e.target as HTMLElement).matches('[data-arm="new-image"] > div')) w.arrivalStarts.push(e.animationName); });
    w.state.items.push({ id: "new-image", kind: "image", title: "New image", preview: 'data:image/svg+xml,<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100"><rect width="100" height="100" fill="skyblue"/></svg>' });
    w.state.count = 2; w.emit(w.state);
    const start = performance.now();
    const sample = () => { const elapsed = performance.now() - start; const card = document.querySelector('[data-arm="new-image"] > div'); if (elapsed > 700 && card) w.arrivalOpacity.push(Number(getComputedStyle(card).opacity)); if (elapsed < 2050) requestAnimationFrame(sample); };
    requestAnimationFrame(sample);
  });
  await expect(focused(page)).toHaveAttribute("data-note", "new-image");
  await page.waitForTimeout(2150);
  expect(await page.evaluate(() => (window as any).arrivalStarts)).toHaveLength(1);
  expect(await page.evaluate(() => Math.min(...(window as any).arrivalOpacity))).toBeGreaterThan(.99);
});

test(`${platform}: occupied shortcuts show persistent replacements and both actions can be rebound`, async ({ page }) => {
  await page.setViewportSize({ width: 420, height: 560 }); await host(page, "preferences", 8, platform);
  await page.evaluate(platform => {
    const w = window as any, oldText = w.preferences.textShortcut, oldOpen = w.preferences.openShortcut;
    w.preferences = { ...w.preferences, textShortcut: { ...oldText, shift: true }, openShortcut: { ...oldOpen, shift: true } };
    w.shortcutChanges = [{ target: "text", requested: oldText, replacement: w.preferences.textShortcut }, { target: "open", requested: oldOpen, replacement: w.preferences.openShortcut }];
    w.emit({ type: "preferences", value: w.preferences, platform, shortcutChanges: w.shortcutChanges });
  }, platform);
  const text = page.locator('[data-shortcut-row="text"]'), open = page.locator('[data-shortcut-row="open"]');
  await expect(text.getByRole("status")).toContainText("被占用，已修改为");
  await expect(open.getByRole("status")).toContainText("被占用，已修改为");
  await expect(open.locator("kbd")).toContainText(platform === "macos" ? ["⌃", "⌥", "⇧", "Space"] : ["Ctrl", "Alt", "Shift", "Space"]);
  await text.getByRole("button").click();
  await expect(text.getByRole("status")).toContainText("被占用，已修改为");
  await expect(open.getByRole("status")).toContainText("被占用，已修改为");
  await expect(text.locator(".native-shortcut-warning")).toBeVisible();
  await expect(open.locator(".native-shortcut-warning")).toBeVisible();
  await page.keyboard.press("Control+Alt+y");
  await expect(text.locator("kbd")).toContainText(platform === "macos" ? ["⌃", "⌥", "Y"] : ["Ctrl", "Alt", "Y"]);
  await expect(text.getByRole("status")).toHaveCount(0);
  await expect(open.getByRole("status")).toContainText("被占用，已修改为");
  await open.getByRole("button").click(); await page.keyboard.press("Control+Alt+Shift+o");
  await expect(open.locator("kbd")).toContainText(platform === "macos" ? ["⌃", "⌥", "⇧", "O"] : ["Ctrl", "Alt", "Shift", "O"]);
  expect(await page.evaluate(() => (window as any).commands.filter((c: any) => c.type === "savePreferences").map((c: any) => c.editingShortcut))).toEqual(["text", "open"]);
  await page.screenshot({ path: path.join(output, `${platform}-editable-shortcuts.png`), omitBackground: true });
});

test(`${platform}: shortcut recording rejects invalid Copy, Escape cancels without closing, and minimizing uses its own command`, async ({ page }) => {
  await host(page, "preferences", 8, platform);
  const row = page.locator('[data-shortcut-row="text"]');
  await row.getByRole("button").click(); await page.keyboard.press("Meta+c");
  await expect(row.getByRole("status")).toContainText("复制");
  await page.keyboard.press("Escape"); await expect(row.getByRole("button")).toHaveAttribute("aria-pressed", "false");
  await expect(page.getByRole("dialog")).toBeVisible();
  expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === "close" || c.type === "savePreferences"))).toBe(false);
  await row.getByRole("button").click();
  await page.evaluate(() => dispatchEvent(new Event("blur")));
  await expect(row.getByRole("button")).toHaveAttribute("aria-pressed", "false");
  expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === "endShortcutRecording"))).toBe(true);
  await page.getByRole("button", { name: "最小化设置", exact: true }).click();
  expect(await page.evaluate(() => (window as any).commands.filter((c: any) => c.type === "minimizePreferences").length)).toBe(1);
});

}

test("the entire native interface loads offline without network requests or missing fonts", async ({ page }) => {
  const requests: string[] = [], errors: string[] = [];
  page.on("request", request => { if (/^https?:/.test(request.url())) requests.push(request.url()); });
  page.on("pageerror", error => errors.push(error.message));
  await host(page); await page.evaluate(() => Promise.all([document.fonts.load('500 13px "Noto Sans SC"', "便签"), document.fonts.load('500 13px "Inter Tight"', "SnapSlot")]));
  expect(await page.evaluate(() => document.fonts.check('500 13px "Noto Sans SC"', "便签") && document.fonts.check('500 13px "Inter Tight"', "SnapSlot"))).toBe(true);
  expect(requests).toEqual([]); expect(errors).toEqual([]);
});


test("Windows uses the same fan, native WebView2 bridge and website settings", async ({ page }) => {
  await host(page, "rail", 30, "windows");
  await expect(page.locator("[data-os=win]")).toHaveCount(1);
  await expect(focused(page)).toHaveCSS("width", "150px");
  await focused(page).click();
  expect(await page.evaluate(() => (window as any).commands.filter((c: any) => c.type === "copy"))).toEqual([{ type: "copy", id: "note-29" }]);
  await focused(page).press("Delete");await expect(page.locator("[data-arm]")).toHaveCount(29);
});

test("Windows settings and tray match the website's platform chrome", async ({ page }) => {
  await page.setViewportSize({ width: 420, height: 640 });await host(page, "preferences", 3, "windows");
  await expect(page.getByRole("dialog")).toHaveCSS("border-radius", "16px");
  await expect(page.getByRole("switch")).toHaveCount(3);
  await expect(page.getByRole("button", { name: "关闭设置" })).toHaveText("×");
  await expect(page.locator("kbd")).toContainText(["Ctrl", "Alt", "T", "Ctrl", "Alt", "Space"]);
  await page.getByRole("button", { name: "石墨", exact: true }).click();await expect(page.locator("main")).toHaveAttribute("data-skin", "graphite");
  await page.getByRole("switch", { name: "固定便签", exact: true }).click();await expect(page.getByRole("switch", { name: "固定便签", exact: true })).toHaveAttribute("aria-checked", "true");
  await page.setViewportSize({ width: 244, height: 170 });await page.goto(entry+"?mode=tray");
  const row=page.getByRole("menuitemcheckbox").last();await row.hover();await expect(row).toHaveCSS("background-color", "rgba(166, 240, 34, 0.14)");
  await expect(row).toHaveCSS("color", "rgb(166, 240, 34)");
});

test("native menu supports arrow, Home and End navigation", async ({ page }) => {
  await host(page,"tray");const rows=page.locator(".native-menu button");
  await rows.first().focus();await page.keyboard.press("End");await expect(rows.last()).toBeFocused();
  await page.keyboard.press("ArrowDown");await expect(rows.first()).toBeFocused();
  await page.keyboard.press("ArrowUp");await expect(rows.last()).toBeFocused();
  await page.keyboard.press("Home");await expect(rows.first()).toBeFocused();
});

test("Quit is separated, fully visible and sends only the native quit command", async ({ page }) => {
  for(const platform of ["macos","windows"] as const){
    await page.setViewportSize({width:244,height:platform==="macos"?140:170});await host(page,"tray",8,platform);
    const quit=page.getByRole("menuitem",{name:"退出边签",exact:true});
    await expect(quit).toBeInViewport({ratio:1});await expect(quit.locator("xpath=preceding-sibling::*[1]")).toHaveJSProperty("tagName","HR");
    await quit.click();expect(await page.evaluate(()=>(window as any).commands.filter((command:any)=>command.type==="quit").length)).toBe(1);
    expect(await page.evaluate(()=>(window as any).commands.some((command:any)=>command.type==="clearNotes"))).toBe(false);
  }
});

for (const platform of ["macos", "windows"] as const) {
  test(`${platform}: recording waits for this app to suspend its shortcuts and accepts foreground key events`, async ({ page }) => {
    await host(page, "preferences", 3, platform);
    await page.evaluate(() => { (window as any).deferRecordingReady = true; });
    const row = page.locator('[data-shortcut-row=text]');
    await row.getByRole("button").click(); await page.keyboard.press("Control+Alt+y");
    expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === "savePreferences"))).toBe(false);
    await page.evaluate(() => { const w = window as any; w.emit({ type: "recordingReady" }); for (const down of [true, false]) w.emit({ type: "shortcutKey", code: "KeyY", key: "Y", down, control: true, alt: true, shift: true, meta: false, repeat: false }); });
    await expect(row.locator("kbd").last()).toHaveText("Y");
    expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === "endShortcutRecording"))).toBe(true);
  });
  test(`${platform}: blank title and settings margins drag, interactive controls do not`, async ({ page }) => {
    await page.setViewportSize({ width: 420, height: 500 });await host(page, "preferences", 3, platform);
    await page.locator("header").dispatchEvent("pointerdown", { button: 0 });
    await page.locator(".native-window").dispatchEvent("pointerdown", { button: 0 });
    await page.mouse.click(414, 90);
    expect(await page.evaluate(() => (window as any).commands.filter((c: any) => c.type === "moveWindow").length)).toBe(3);
    await page.getByRole("switch").first().click();
    expect(await page.evaluate(() => (window as any).commands.filter((c: any) => c.type === "moveWindow").length)).toBe(3);
    await expect(page.locator(".native-window")).toHaveCSS("animation-name", "none");
    await expect(page.locator('[data-mode=preferences]')).toHaveCSS("overflow", "hidden");
  });
}


for (const platform of ["macos", "windows"] as const) {
  test(`${platform}: conflict refresh during recording preserves the other shortcut when saving`, async ({ page }) => {
    await host(page, "preferences", 3, platform);
    const row = page.locator('[data-shortcut-row=text]');
    await row.getByRole("button").click();
    await page.evaluate(platform => {
      const w = window as any, old = w.preferences.openShortcut;
      w.preferences = { ...w.preferences, openShortcut: { ...old, shift: true } };
      w.shortcutChanges = [{ target: "open", requested: old, replacement: w.preferences.openShortcut }];
      w.emit({ type: "preferences", value: w.preferences, platform, shortcutChanges: w.shortcutChanges });
    }, platform);
    await expect(page.locator('[data-shortcut-row=open]').getByRole("status")).toContainText("被占用");
    expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === "savePreferences"))).toBe(false);
    await page.keyboard.press("Control+Alt+y");
    expect(await page.evaluate(() => (window as any).preferences.openShortcut.shift)).toBe(true);
    await expect(page.locator('[data-shortcut-row=open]').getByRole("status")).toContainText("被占用");
  });
}

for(const platform of ["macos","windows"] as const){
 test(`${platform}: reading a full note enlarges it, Escape restores the note and copy feedback stays small`,async({page})=>{
  await page.setViewportSize({width:1280,height:640});await host(page,"rail",3,platform);
  await focused(page).press('Space');await expect(page.getByRole('dialog',{name:'放大便签'})).toContainText('发给设计组看');
  await expect.poll(()=>page.evaluate(()=>(window as any).commands.some((c:any)=>c.type==='preview'&&c.id==='note-2'))).toBe(true);
  await expect(page.locator('[data-native-region=__preview]')).toBeInViewport({ratio:1});
  await page.keyboard.press('Escape');await expect(page.getByRole('dialog')).toHaveCount(0);await expect(focused(page)).toBeFocused();
  expect(await page.evaluate(()=>(window as any).commands.some((c:any)=>c.type==='collapse'))).toBe(false);
  await focused(page).press('Enter');const status=page.locator('[role=status]').filter({hasText:'已复制'}),r=(await status.boundingBox())!,face=(await focused(page).boundingBox())!;
  expect(r.height).toBeLessThanOrEqual(22);expect(face.x+face.width-r.x-r.width).toBeLessThanOrEqual(9);
 });
 test(`${platform}: selected note words can be collected by shortcut without a floating chip while the full card still drags`,async({page})=>{
  await host(page,"rail",3,platform);await focused(page).locator('[data-note-text]').dblclick({position:{x:24,y:18}});
  await expect.poll(()=>page.evaluate(()=>getSelection()?.toString().trim().length||0)).toBeGreaterThan(0);
  const selected=await page.evaluate(()=>getSelection()!.toString().trim());
  await expect(page.locator('.native-selection')).toHaveCount(0);
  await page.evaluate(()=>dispatchEvent(new KeyboardEvent('keydown',{code:'KeyT',key:'t',ctrlKey:true,altKey:true,bubbles:true})));
  expect(await page.evaluate(()=>(window as any).commands.filter((c:any)=>c.type==='collectText'))).toEqual([{type:'collectText',text:selected}]);
  const r=(await focused(page).boundingBox())!;await page.mouse.move(r.x+50,r.y+30);await page.mouse.down();await page.waitForTimeout(180);await page.mouse.move(r.x+75,r.y+40);await page.mouse.up();
  expect(await page.evaluate(()=>(window as any).commands.filter((c:any)=>c.type==='drag'))).toHaveLength(1);
 });

}

test('native settings and notes stay readable in six languages with no desktop tutorial',async({page})=>{
 for(const platform of ['macos','windows'] as const){
  await page.setViewportSize({width:420,height:760});await host(page,'preferences',3,platform);
  for(const locale of ['en','zh-Hans','zh-Hant','ja','ko','es']){
   await page.getByRole('combobox').selectOption(locale);await expect(page.locator('html')).toHaveAttribute('lang',locale);
   await expect(page.getByRole('dialog')).toBeInViewport({ratio:1});expect(await page.evaluate(()=>document.documentElement.scrollWidth)).toBe(420);
   await expect(page.locator('.native-coach,.native-guide-restart')).toHaveCount(0);
  }
 }
});

test('quick scratch note, preview navigation/editing/OCR, floating sticky mode, drop banner and manual update check work across platforms', async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 640 });
  await host(page, 'rail', 0, 'macos');

  // 1a. Clicking "+ 记一句" in empty state opens the composer (must have pointer-events: auto)
  await expect(page.locator('.native-empty-add')).toHaveCSS('pointer-events', 'auto');
  await page.locator('.native-empty-add').click();
  await expect(page.locator('[data-native-region=__composer]')).toBeVisible();
  await page.locator('[data-native-region=__composer] textarea').fill('空状态点的第一条');
  await page.getByRole('button', { name: '保存', exact: true }).click();
  await expect(page.locator('[data-native-region=__composer]')).toHaveCount(0);
  await expect(focused(page)).toContainText('空状态点的第一条');

  // 1b. Clicking "+ 记一句" quick trigger when notes exist also works
  await expect(page.locator('.native-quick-trigger')).toHaveCSS('pointer-events', 'auto');
  await page.locator('.native-quick-trigger').click();
  await expect(page.locator('[data-native-region=__composer]')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.locator('[data-native-region=__composer]')).toHaveCount(0);

  // Seed 3 regular notes and verify keyboard N shortcut as well
  await host(page, 'rail', 3, 'macos');
  await focused(page).focus();
  await page.keyboard.press('n');
  await expect(page.locator('[data-native-region=__composer]')).toBeVisible();
  await page.locator('[data-native-region=__composer] textarea').fill('临时记录一个好点子');
  await page.getByRole('button', { name: '保存', exact: true }).click();
  await expect(page.locator('[data-native-region=__composer]')).toHaveCount(0);
  await expect(focused(page)).toContainText('临时记录一个好点子');

  // 2. Preview stepping, inline text edit, and image OCR
  await focused(page).press('Space');
  const dialog = page.getByRole('dialog', { name: '放大便签' });
  await expect(dialog).toContainText('临时记录一个好点子');
  await dialog.getByRole('button', { name: '编辑', exact: true }).click();
  await dialog.locator('textarea').fill('已修改的便签内容');
  await dialog.getByRole('button', { name: '保存', exact: true }).click();
  await expect(dialog).toContainText('已修改的便签内容');
  await page.keyboard.press('ArrowLeft');
  await expect(dialog).toContainText('发给设计组看');
  await page.keyboard.press('Escape');
  await expect(dialog).toHaveCount(0);

  // Image note full-res preview + OCR flow
  await page.evaluate(() => {
    const w = window as any;
    w.state.items.push({ id: 'img-1', kind: 'image', title: 'Figma · 14:25', preview: 'data:image/svg+xml,<svg xmlns="http://www.w3.org/2000/svg" width="80" height="60"><rect width="80" height="60" fill="purple"/></svg>' });
    w.state.count = w.state.items.length;
    w.emit(w.state);
  });
  await expect(focused(page)).toHaveAttribute('data-note', 'img-1');
  await focused(page).focus();
  await focused(page).press('Space');
  await page.evaluate(() => (window as any).emit({ type: 'previewImage', id: 'img-1', src: 'data:image/svg+xml,<svg xmlns="http://www.w3.org/2000/svg" width="200" height="120"><rect width="200" height="120" fill="teal"/></svg>' }));
  await expect(page.locator('[data-preview-content] img')).toHaveAttribute('src', /teal/);
  await page.getByRole('button', { name: '提取文字', exact: true }).click();
  await page.evaluate(() => (window as any).emit({ type: 'ocrResult', id: 'img-1', text: '识别出来的文字' }));
  await expect(page.locator('[data-ocr-result]')).toContainText('识别出来的文字');
  // Verify preview header buttons neither overflow nor overlap each other.
  const previewHeaderOk = await page.evaluate(() => {
    const btns = Array.from(document.querySelectorAll('.native-preview > header button'));
    for (let i = 0; i < btns.length; i++) {
      const r1 = btns[i].getBoundingClientRect();
      if (btns[i].scrollWidth > btns[i].clientWidth + 2) return false;
      for (let j = i + 1; j < btns.length; j++) {
        const r2 = btns[j].getBoundingClientRect();
        if (Math.min(r1.right, r2.right) - Math.max(r1.left, r2.left) > 0.5 && Math.min(r1.bottom, r2.bottom) - Math.max(r1.top, r2.top) > 0.5) return false;
      }
    }
    return btns.length >= 6;
  });
  expect(previewHeaderOk).toBe(true);
  await dialog.getByRole('button', { name: '独立悬浮', exact: true }).click();
  expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === 'float' && c.id === 'img-1'))).toBe(true);

  // 3. Drop-to-slot banner
  await page.evaluate(() => (window as any).emit({ type: 'dropTarget', active: true }));
  await expect(page.locator('.native-drop-banner')).toContainText('松开即可收为便签');
  await page.evaluate(() => (window as any).emit({ type: 'dropTarget', active: false }));
  await expect(page.locator('.native-drop-banner')).toHaveCount(0);

  // 4. Synced custom textShortcut inside rail
  await page.evaluate(() => {
    const w = window as any;
    w.preferences.textShortcut = { key: 'KeyK', control: true, alt: true, shift: true, meta: false };
    w.emit({ type: 'preferences', value: w.preferences, platform: 'macos', shortcutChanges: [] });
  });
  await page.keyboard.press('Home');
  await expect(focused(page)).toHaveAttribute('data-index', '0');

  // 5. Standalone floating sticky window mode
  await page.setViewportSize({ width: 340, height: 240 });
  await host(page, 'float', 1, 'macos');
  await page.evaluate(() => (window as any).emit({
    type: 'floatNote',
    item: { id: 'float-1', kind: 'text', title: '悬浮对照', text: '一直留在屏幕角落' },
    appearance: 'glass',
    locale: 'zh-Hans',
    reducedMotion: false,
    platform: 'macos',
    opacity: 1,
  }));
  await expect(page.locator('.native-float-root')).toContainText('一直留在屏幕角落');
  await page.getByRole('button', { name: '切换透明度', exact: true }).click();
  expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === 'setFloatOpacity' && c.opacity === 0.85))).toBe(true);
  await page.keyboard.press('Escape');
  expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === 'closeFloat' && c.id === 'float-1'))).toBe(true);

  // 6. Manual update check in settings
  await page.setViewportSize({ width: 420, height: 700 });
  await host(page, 'preferences', 2, 'macos');
  await page.getByRole('button', { name: '检查更新', exact: true }).click();
  expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === 'checkUpdates'))).toBe(true);
  await page.evaluate(() => (window as any).emit({
    type: 'updateStatus',
    value: { status: 'available', currentVersion: '1.1.3', latestVersion: 'v1.2.0', releaseUrl: 'https://github.com/LING-0001/RimNote/releases/tag/v1.2.0' },
  }));
  await expect(page.locator('[data-update-row]')).toContainText('v1.2.0');
  await page.getByRole('button', { name: '前往下载', exact: true }).click();
  expect(await page.evaluate(() => (window as any).commands.some((c: any) => c.type === 'openUrl'))).toBe(true);
});
