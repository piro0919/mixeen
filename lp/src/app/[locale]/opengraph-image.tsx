import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { ImageResponse } from "next/og";
import { getTranslations } from "next-intl/server";
import { routing } from "@/i18n/routing";

export const alt = "Mixeen";
export const size = { width: 1200, height: 630 };
export const contentType = "image/png";

/* ビルド時に焼く。動的なままだと public/ が関数側に含まれず、本番で画像を読めずに 500 になる */
export function generateStaticParams(): { locale: string }[] {
  return routing.locales.map((locale) => ({ locale }));
}

export default async function OgImage({
  params,
}: {
  params: Promise<{ locale: string }>;
}): Promise<ImageResponse> {
  const { locale } = await params;
  const t = await getTranslations({ locale, namespace: "hero" });
  /* 書体は使う文字だけに絞ったものを同梱している。見出しを変えたら assets/README.md の手順で作り直す */
  const [icon, font] = await Promise.all([
    readFile(join(process.cwd(), "public/icon.png")),
    readFile(join(process.cwd(), "assets/MPLUSRounded1c-ExtraBold-subset.ttf")),
  ]);

  return new ImageResponse(
    <div
      style={{
        alignItems: "center",
        background: "#fff3e0",
        color: "#2e1f14",
        display: "flex",
        gap: 36,
        height: "100%",
        justifyContent: "center",
        width: "100%",
      }}
    >
      {/* biome-ignore lint/performance/noImgElement: next/image is not available in ImageResponse */}
      <img
        alt=""
        height={400}
        src={`data:image/png;base64,${icon.toString("base64")}`}
        width={400}
      />
      <div style={{ display: "flex", flexDirection: "column" }}>
        <div style={{ fontSize: 136, letterSpacing: -4, lineHeight: 1.1 }}>Mixeen</div>
        <div style={{ color: "#e8202f", display: "flex", fontSize: 46, marginTop: 16 }}>
          {`${t("before")}${t("mark")}${t("after")}`}
        </div>
      </div>
    </div>,
    { ...size, fonts: [{ data: font, name: "M PLUS Rounded 1c", style: "normal", weight: 800 }] },
  );
}
