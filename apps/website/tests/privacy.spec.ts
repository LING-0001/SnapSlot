import {test, expect} from '@playwright/test';
import path from 'node:path';
import policy from '../lib/privacy.json';

test('six localized privacy pages match the bundled policy and fit desktop and mobile', async ({page}) => {
  for (const [locale, copy] of Object.entries(policy)) {
    for (const [width, height] of [[1280, 900], [390, 844]]) {
      await page.setViewportSize({width, height});
      await page.goto(`/${locale}/privacy/`);
      await page.evaluate(() => document.fonts.ready);
      await page.evaluate(() => new Promise<void>(resolve => requestAnimationFrame(() => requestAnimationFrame(() => resolve()))));
      await expect(page.getByRole('heading', {level: 1})).toHaveText(copy.title);
      await expect(page.locator('main section')).toHaveCount(copy.sections.length);
      await expect(page.locator('main')).toContainText('e1347605313@gmail.com');
      expect(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth)).toBe(false);
      await expect(page.getByRole('link', {name: copy.back})).toHaveAttribute('href', `/${locale}/`);
      if (locale === 'zh-Hans') await page.screenshot({path: path.resolve(__dirname, `../../../artifacts/qa/mac-app-store/privacy-${width}.png`), fullPage: true});
    }
  }
});
