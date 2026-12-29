import {
  AppWindowMac,
  Download,
  History,
  ListMusic,
  RotateCcw,
  Timer,
  Volume2,
} from "lucide-react";
import Image from "next/image";
import { getTranslations, setRequestLocale } from "next-intl/server";
import { Link } from "@/i18n/navigation";
import { LanguageSwitch } from "./language-switch";
import { Scene } from "./scene";

const REPO = "https://github.com/piro0919/mixeen";
const DOWNLOAD = `${REPO}/releases/latest`;
const FEATURE_ICONS = [ListMusic, History, Timer, Volume2, RotateCcw, AppWindowMac];
const FEATURE_COLORS = ["text-berry", "text-[#d98a00]", "text-kiwi"];

type PageProps = { params: Promise<{ locale: string }> };

export default async function Page({ params }: PageProps) {
  const { locale } = await params;
  setRequestLocale(locale);

  const t = await getTranslations();
  const features = t.raw("features") as { title: string; body: string }[];
  const faq = t.raw("faq") as { q: string; a: string }[];

  return (
    <>
      <header className="mx-auto flex max-w-[1180px] items-center justify-between px-5 py-5 sm:px-8">
        <span className="flex items-center gap-2 font-round text-[20px]">
          <Image alt="" height={40} src="/icon.png" width={40} />
          Mixeen
        </span>
        <nav className="flex items-center gap-5 font-medium text-[14px] sm:gap-7">
          <a className="hover:text-berry" href={REPO}>
            {t("nav.source")}
          </a>
          <LanguageSwitch />
          <a
            className="hidden rounded-xl bg-peach px-4 py-2.5 transition hover:bg-[#ffd5a8] sm:block"
            href={DOWNLOAD}
          >
            {t("nav.download")}
          </a>
        </nav>
      </header>

      <main>
        <section className="mx-auto max-w-[1100px] px-5 pt-10 sm:px-8 sm:pt-16">
          <div className="lg:px-14">
            <h1 className="font-round text-[44px] leading-[1.25] tracking-[-0.02em] sm:text-[76px] lg:text-[88px]">
              <Phrases>{t("hero.before")}</Phrases>
              <span className="inline-block whitespace-nowrap">
                <SliderWord>{t("hero.mark")}</SliderWord>
                {t("hero.after")}
              </span>
            </h1>
            <p className="mt-8 max-w-[600px] text-[17px] text-ink-2 leading-[1.8] sm:mt-10 sm:text-[19px]">
              {t("hero.lead")}
            </p>
            <div className="mt-8 flex flex-wrap items-center gap-3">
              <DownloadButton label={t("hero.download")} />
              <Brew />
            </div>
            <p className="mt-4 text-[13px] text-ink-2">{t("hero.requirement")}</p>
          </div>
          <div className="mt-12 sm:mt-16">
            <Scene />
          </div>
        </section>

        <section className="mx-auto grid max-w-[1000px] gap-x-12 gap-y-10 px-6 py-20 sm:grid-cols-2 sm:py-28 lg:grid-cols-3">
          {features.map((feature, index) => {
            const Icon = FEATURE_ICONS[index];

            return (
              <div key={feature.title}>
                <Icon
                  aria-hidden
                  className={FEATURE_COLORS[index % FEATURE_COLORS.length]}
                  size={30}
                  strokeWidth={2.2}
                />
                <h2 className="mt-4 font-bold text-[18px]">{feature.title}</h2>
                <p className="mt-2 text-[15px] text-ink-2 leading-[1.75]">{feature.body}</p>
              </div>
            );
          })}
        </section>

        <section className="bg-white/55 py-20 sm:py-28">
          <dl className="mx-auto max-w-[680px] space-y-11 px-6">
            {faq.map((item) => (
              <div key={item.q}>
                <dt className="font-round text-[21px] leading-snug sm:text-[24px]">{item.q}</dt>
                <dd className="mt-3 text-[16px] text-ink-2 leading-[1.85]">{item.a}</dd>
              </div>
            ))}
          </dl>
        </section>

        <section className="bg-peach px-6 py-20 text-center sm:py-28">
          <Image alt="" className="mx-auto" height={150} src="/icon.png" width={150} />
          <h2 className="mx-auto mt-5 max-w-[760px] font-round text-[30px] leading-[1.4] sm:text-[44px]">
            <Phrases>{t("cta.title")}</Phrases>
          </h2>
          <div className="mt-9 flex flex-wrap items-center justify-center gap-3">
            <DownloadButton label={t("cta.download")} />
            <Brew light />
          </div>
        </section>
      </main>

      <footer className="flex flex-wrap items-center justify-center gap-x-7 gap-y-3 px-6 py-10 text-[14px] text-ink-2">
        <a className="hover:text-berry" href={REPO}>
          GitHub
        </a>
        <a className="hover:text-berry" href={`${REPO}/releases`}>
          {t("footer.releases")}
        </a>
        <Link className="hover:text-berry" href="/privacy">
          {t("footer.privacy")}
        </Link>
        <a className="hover:text-berry" href="https://buymeacoffee.com/piro0919">
          Buy Me a Coffee
        </a>
      </footer>
    </>
  );
}

/// 見出しの語の下に、アイコンと同じつまみを敷く
function SliderWord({ children }: { children: string }) {
  return (
    <span className="relative inline-block pb-[0.24em]">
      {children}
      <span
        aria-hidden="true"
        className="absolute inset-x-0 bottom-0 h-[0.16em] rounded-full bg-berry/25"
      >
        <span className="absolute inset-y-0 left-0 w-[68%] rounded-full bg-berry" />
        <span className="absolute top-1/2 left-[68%] size-[0.32em] -translate-x-1/2 -translate-y-1/2 rounded-full bg-white shadow-[0_0.03em_0.1em_rgb(90_30_0/0.45)]" />
      </span>
    </span>
  );
}

function DownloadButton({ label }: { label: string }) {
  return (
    <a
      className="flex h-13 items-center gap-2.5 rounded-2xl bg-ink px-6 font-semibold text-[16px] text-white shadow-[0_10px_24px_-10px_rgb(46_31_20/0.7)] transition hover:bg-[#4a3424]"
      href={DOWNLOAD}
    >
      <Download aria-hidden size={19} strokeWidth={2.4} />
      {label}
    </a>
  );
}

function Brew({ light = false }: { light?: boolean }) {
  return (
    <code
      className={`flex min-h-13 items-center rounded-2xl px-5 text-[12px] sm:text-[14px] ${light ? "bg-white/60" : "bg-peach"}`}
    >
      brew install --cask piro0919/tap/mixeen
    </code>
  );
}

/** 日本語の見出しを「、」でだけ折り返す。word-break: auto-phrase は Firefox で効かない */
function Phrases({ children }: { children: string }) {
  if (!children.includes("、")) return children;

  return children.split(/(?<=、)/).map((phrase) => (
    <span className="inline-block whitespace-nowrap" key={phrase}>
      {phrase}
    </span>
  ));
}
