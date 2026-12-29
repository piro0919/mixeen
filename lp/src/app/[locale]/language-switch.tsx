"use client";

import { useLocale } from "next-intl";
import { Link, usePathname } from "@/i18n/navigation";

/// もう一方の言語へのリンクを1つだけ出す
export function LanguageSwitch() {
  const locale = useLocale();
  const pathname = usePathname();
  const other = locale === "ja" ? "en" : "ja";

  return (
    <Link className="hover:text-berry" href={pathname} hrefLang={other} lang={other} locale={other}>
      {other === "ja" ? "日本語" : "English"}
    </Link>
  );
}
