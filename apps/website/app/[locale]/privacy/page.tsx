import type { Metadata } from "next";
import { notFound } from "next/navigation";
import LegalDocument from "@linglinglab/web-ui/legal-document";
import { localeNames, locales, type Locale } from "@/lib/locales";
import policy from "@/lib/privacy.json";
import { snapshotCopy } from "@/lib/snapshot-copy";

export const dynamicParams = false;

export function generateStaticParams() {
  return locales.map((locale) => ({ locale }));
}

export async function generateMetadata({
  params,
}: {
  params: Promise<{ locale: string }>;
}): Promise<Metadata> {
  const { locale } = await params;
  if (!locales.includes(locale as Locale)) return {};
  return {
    title: `${policy[locale as Locale].title} · RimNote`,
    alternates: {
      canonical: `https://rimnote.linglinglab.top/${locale}/privacy/`,
    },
  };
}

const tocLabel: Record<Locale, string> = {
  "zh-Hans": "目录",
  "zh-Hant": "目錄",
  en: "Contents",
  ja: "目次",
  ko: "목차",
  es: "Contenido",
};

const skipLabel: Record<Locale, string> = {
  "zh-Hans": "跳至正文",
  "zh-Hant": "跳至正文",
  en: "Skip to content",
  ja: "本文へ移動",
  ko: "본문으로 이동",
  es: "Ir al contenido",
};

const printLabel: Record<Locale, string> = {
  "zh-Hans": "打印或保存 PDF",
  "zh-Hant": "列印或儲存 PDF",
  en: "Print or save PDF",
  ja: "印刷・PDF保存",
  ko: "인쇄 또는 PDF 저장",
  es: "Imprimir o guardar PDF",
};

const publisherMetaLabel: Record<Locale, string> = {
  "zh-Hans": "发布方",
  "zh-Hant": "發布方",
  en: "Publisher",
  ja: "発行者",
  ko: "게시자",
  es: "Editor",
};

export default async function PrivacyPage({
  params,
}: {
  params: Promise<{ locale: string }>;
}) {
  const { locale } = await params;
  if (!locales.includes(locale as Locale)) notFound();
  const currentLocale = locale as Locale;
  const copy = policy[currentLocale];
  const t = snapshotCopy[currentLocale];
  const home = `${(process.env.NEXT_PUBLIC_HOME_URL || "https://linglinglab.top").replace(/\/+$/, "")}/${currentLocale}/`;

  return (
    <LegalDocument
      locale={currentLocale}
      brand={{
        name: t.name,
        subname: currentLocale.startsWith("zh") ? "RimNote" : undefined,
        icon: "/brand/current/snapslot.png",
        href: `/${currentLocale}/`,
        backLabel: copy.back,
        badge: "RimNote",
      }}
      theme={{
        appearance: "dark",
        accent: "#a6f022",
        accentDark: "#a6f022",
        accentSoft: "rgba(166, 240, 34, 0.12)",
        accentSoftDark: "rgba(166, 240, 34, 0.12)",
        accentBorder: "rgba(166, 240, 34, 0.28)",
        accentBorderDark: "rgba(166, 240, 34, 0.28)",
        glow: "rgba(166, 240, 34, 0.12)",
        glowDark: "rgba(166, 240, 34, 0.12)",
      }}
      skipLabel={skipLabel[currentLocale]}
      bodyAriaLabel={copy.title}
      contentsLabel={tocLabel[currentLocale]}
      languageLabel={t.language}
      languages={locales.map((id) => ({
        code: id,
        label: localeNames[id],
        href: `/${id}/privacy/`,
      }))}
      printLabel={printLabel[currentLocale]}
      showPrint
      title={copy.title}
      intro={copy.intro}
      meta={[{ label: publisherMetaLabel[currentLocale], value: "LingLingLab" }]}
      sections={copy.sections.map(([heading, body], index) => ({
        id: `privacy-section-${index + 1}`,
        heading,
        paragraphs: body.split(/\n\s*\n/),
      }))}
      footer={{
        copyright: `© ${new Date().getFullYear()} LingLingLab`,
        links: [
          { label: copy.back, href: `/${currentLocale}/` },
          { label: t.support, href: "mailto:e1347605313@gmail.com" },
          {
            label: "GitHub",
            href: "https://github.com/LING-0001/RimNote",
            external: true,
          },
          {
            label: "LingLingLab",
            href: home,
            external: true,
            highlight: true,
            ariaLabel: t.back,
          },
        ],
      }}
    />
  );
}
