import { BatteryMedium, SlidersHorizontal, Wifi } from "lucide-react";
import Image from "next/image";
import { useLocale, useTranslations } from "next-intl";

/// Mac の画面に見立てた場面。一覧は本物の画面写真（lp/assets/README.md）で、壁紙とメニューバーだけここで描く
export function Scene() {
  const t = useTranslations("hero");
  const locale = useLocale();

  return (
    <div className="relative h-[430px] overflow-hidden rounded-[28px] shadow-[0_30px_70px_-30px_rgb(140_60_10/0.55)] sm:h-[500px] sm:rounded-[40px]">
      <Wallpaper />
      <div className="absolute inset-x-0 top-0 flex h-10 items-center justify-end gap-4 bg-white/15 px-5 text-white sm:px-7">
        <span className="-mx-1.5 rounded-full bg-white/30 px-2.5 py-1">
          <SlidersHorizontal aria-hidden size={17} strokeWidth={2.2} />
        </span>
        <Wifi aria-hidden size={18} strokeWidth={2.4} />
        <BatteryMedium aria-hidden size={22} strokeWidth={2} />
        <span className="font-medium text-[14px] tabular-nums">{t("clock")}</span>
      </div>
      <Image
        alt={t("shot")}
        className="absolute top-[52px] right-4 w-[min(320px,calc(100%-32px))] drop-shadow-[0_18px_30px_rgb(60_10_0/0.45)] sm:right-8 lg:right-[139px] lg:w-[430px]"
        height={404}
        priority
        src={`/panel-${locale}.png`}
        unoptimized
        width={584}
      />
      <Image
        alt=""
        className="absolute -bottom-3 left-1 w-[170px] sm:bottom-4 sm:left-4 sm:w-[210px] lg:left-14 lg:w-[330px]"
        height={512}
        priority
        src="/icon.png"
        width={512}
      />
    </div>
  );
}

/// ミキサーで混ざっていく果物の色の層
function Wallpaper() {
  return (
    <svg
      aria-hidden="true"
      className="absolute inset-0 h-full w-full"
      preserveAspectRatio="xMidYMid slice"
      viewBox="0 0 1100 500"
    >
      <defs>
        <linearGradient id="berry" x1="0" x2="1" y1="0" y2="1">
          <stop offset="0" stopColor="#ff6a5e" />
          <stop offset="1" stopColor="#c90f2b" />
        </linearGradient>
        <linearGradient id="orange" x1="0" x2="1" y1="0" y2="1">
          <stop offset="0" stopColor="#ffa257" />
          <stop offset="1" stopColor="#f4511e" />
        </linearGradient>
        <linearGradient id="banana" x1="0" x2="1" y1="0" y2="1">
          <stop offset="0" stopColor="#ffe27a" />
          <stop offset="1" stopColor="#ffb012" />
        </linearGradient>
        <linearGradient id="kiwi" x1="0" x2="1" y1="0" y2="1">
          <stop offset="0" stopColor="#a5dc5a" />
          <stop offset="1" stopColor="#3f9d25" />
        </linearGradient>
        <filter height="140%" id="lift" width="120%" x="-10%" y="-20%">
          <feDropShadow dy="-8" floodColor="#7a1500" floodOpacity="0.28" stdDeviation="14" />
        </filter>
      </defs>
      <rect fill="url(#berry)" height="500" width="1100" />
      <path
        d="M0 170C180 60 330 90 520 190S880 330 1100 170V500H0Z"
        fill="url(#orange)"
        filter="url(#lift)"
      />
      <path
        d="M0 300C200 170 380 210 560 300S900 420 1100 300V500H0Z"
        fill="url(#banana)"
        filter="url(#lift)"
      />
      <path
        d="M0 440C220 330 400 350 600 420S920 500 1100 410V500H0Z"
        fill="url(#kiwi)"
        filter="url(#lift)"
      />
    </svg>
  );
}
