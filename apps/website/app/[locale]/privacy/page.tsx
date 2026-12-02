import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { locales, type Locale } from "@/lib/locales";
import policy from "@/lib/privacy.json";

export const dynamicParams = false;
export function generateStaticParams() { return locales.map(locale => ({locale})); }
export async function generateMetadata({params}: {params: Promise<{locale: string}>}): Promise<Metadata> {
  const {locale} = await params;
  if (!locales.includes(locale as Locale)) return {};
  return {title: `${policy[locale as Locale].title} · RimNote`, alternates: {canonical: `https://rimnote.linglinglab.top/${locale}/privacy/`}};
}
export default async function PrivacyPage({params}: {params: Promise<{locale: string}>}) {
  const {locale} = await params;
  if (!locales.includes(locale as Locale)) notFound();
  const copy = policy[locale as Locale];
  return <main className="ss-privacy">
    <a href={`/${locale}/`}>{copy.back}</a>
    <h1>{copy.title}</h1><p>{copy.intro}</p>
    {copy.sections.map(([title, body]) => <section key={title}><h2>{title}</h2><p>{body}</p></section>)}
  </main>;
}
