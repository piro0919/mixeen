# assets

`MPLUSRounded1c-ExtraBold-subset.ttf` is the face drawn into the Open Graph card
(`src/app/[locale]/opengraph-image.tsx`), cut down to the characters the card shows. A missing
character silently falls back to another face, so rebuild it when the headline changes:

```sh
curl -fsSL -o /tmp/mpr.ttf \
  https://github.com/google/fonts/raw/main/ofl/mplusrounded1c/MPLUSRounded1c-ExtraBold.ttf
pyftsubset /tmp/mpr.ttf --text="音量を、アプリごとに。" --unicodes="U+0020-007E" \
  --output-file=MPLUSRounded1c-ExtraBold-subset.ttf
```

`public/panel-ja.png` and `public/panel-en.png` are captures of the real list, opened with:

```sh
open -n Mixeen.app --args -AppleLanguages "(ja)" --demo /Applications/zoom.us.app \
  /System/Applications/Music.app \
  @/System/Cryptexes/App/System/Applications/Safari.app \
  -/System/Applications/Podcasts.app
```

`public/icon.png` and the favicon come from `../assets/AppIcon.png`.
