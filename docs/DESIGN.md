# DESIGN.md — Kyora (Flutter)

> Adaptasi repo dari DESIGN.md owner (versi Kotlin/Compose, 2026-12-27).
> Isi aturan sama; pemetaan token/komponen ke Flutter ada di tabel ini.
> Prioritas konflik (§0): keselamatan user > token tema > file ini > kode lama.

| Kotlin | Flutter (repo ini) |
|---|---|
| `ui/theme/Color.kt`, `StyleStore.kt` | `lib/ui/theme.dart` (`K.*`, `Aksen`, `ThemeController`) |
| `KyoraPrimary` / `KyoraAksiIsi` / `KyoraPrimaryBrush` | `K.accent` / `K.action` / `K.primaryBrush` |
| `KacaTipis` / `KacaSedang` / `KacaKuat` | `K.kacaTipis` / `K.kacaSedang` / `K.kacaKuat` |
| `KyoraSheetSurface` / `KacaDialog` / `WarnaNavBar` | `K.sheetSurface` (`#141319`) |
| `KyoraAlertDialog`, `permukaanPopup` | `showKyoraDialog` (`lib/ui/widgets/kyora_komponen.dart`) |
| `KyoraSheet`, `SheetHeader`, `KyoraDragHandle` | `showKyoraSheet` + komponen di `kyora_komponen.dart` |
| `KyoraIcons` | `lib/ui/kyora_icons.dart` |
| `LocalKyoraDimens`, `ruangBawahNavbar/Aman` | `K.paddingLayar(lebar)`, `K.ruangBawahNavbar/Aman` |
| `kyoraClickable` / `kyoraClickableTight` | press scale 0.96 / 0.93 di komponen bersama |
| `Routes.MAIN` (5 tab) | shell utama Home/Explore/Schedule/Library/Profile |
| `KyroomSesi.sumberNobar` | sesi Kyroom client (jangan reload episode/server sama) |

Catatan owner yang tetap berlaku di Flutter: tema obrolan chat sudah
dihapus (jangan hidupkan lagi), splash masuk lembut/smooth tetap.


## Redesign ui-konsisten (fondasi, branch `ui/redesign-fondasi`)

Skill owner `ui-konsisten` adalah acuan redesign ini. Konflik skill vs
DESIGN lama di bawah: **skill menang** untuk redesign (permukaan bar/modal
blur 82/86% + hairline, surface putih 7/10/14%), dengan fallback Basic dan
kontras teks ≥4.5. Bagian lama di bawah dipertahankan sebagai referensi
Kotlin/paritas; yang bertentangan dengan bagian ini tidak berlaku lagi
untuk layar yang sudah dimigrasi.

### Profil proyek (§0 skill)

| Setting | Kyora |
|---|---|
| Platform/framework | Android, Flutter (Kotlin/Compose = referensi paritas) |
| Tipe app | Streaming + chat + game sosial (clan/gacha/Kyroom) |
| Gaya | **Glass** (streaming/chat §11 skill) |
| Aksen | Theme picker Kyora existing (8 aksen, `katalogAksen`); aksen = warna `primary` picker |
| Sumber warna | Theme picker user; blok warna banner/kategori/gacha dari data |
| Tema | **Gelap identitas (default)**; token terang ada + mekanisme switch, belum diaktifkan (lihat Light) |
| Font | Plus Jakarta Sans |
| Bahasa | Bahasa Indonesia mapan (copy lama Inggris di navbar/label dipertahankan sampai area pemiliknya migrasi; jangan campur dalam satu kontrol) |
| Keputusan owner tetap | Tema obrolan chat dihapus, splash lembut, chat rapi, navbar hanya 5 tab utama |

### Pemetaan token skill → Flutter (`lib/ui/theme.dart`)

| Skill | Flutter |
|---|---|
| `accent` / `onAccent` / `accentText` / `accentTint` | `K.accent` / `K.onAccent` / `K.accentText` / `K.accentTint` (20% gelap, 14% terang); `onColor()`, `teksDiPermukaan()`, `rasioKontras()` |
| `textPrimary/Secondary/Muted` | `K.textPrimary` `#F5F5F7` / `K.textSecondary` `#DCDCE4` / `K.textMuted` `#BDBFCB` (terang: `#16161C`/`#3F404A`/`#50515E`) |
| Makna success/warning/danger/info/premium + on-fill | `K.success/onSuccess`, `K.warning/onWarning` (`#F97316`), `K.danger/onDanger`, `K.info/onInfo`, `K.premium/onPremium`; sebagai teks: `K.teksMakna(warna)` / `K.dangerText` dll |
| `surface1/2/3`, `divider`, `bar`, `modal`, `mediaScrim` | `K.surface1/2/3`, `K.divider`, `K.bar`, `K.modal`, `K.mediaScrim`; resolusi murni `gayaPermukaan(level, brightness:, transparansi:)` |
| `AppSurface` | `KyoraSurface(level:, child:, borderRadius:, padding:, margin:)` di `lib/ui/widgets/kyora_surface.dart`; level `KyoraSurfaceLevel.surface1/2/3/bar/modal` |
| Latar + glow | `K.backgroundTop/Middle/Bottom`, `K.backgroundGradient` (campuran aksen 4%), `KyoraBackdrop` glow aksen ≤8% (`K.glowMaks`) |
| Tipografi §5 + tabular | `KyoraTeks.headline/judulSeksi/judulPopup/judulBaris/tombol/body/bodyPanjang/bodyKecil/caption/labelGrup/badge/angka`, `KyoraTeks.fiturAngkaTabular` |
| Layout §4 | `K.space4…32`, `K.paddingLayar(lebar)` 12/16/24/32, `K.lebarMaksPengaturan` 600 / `lebarMaksBaca` 720 / `lebarMaksGrid` 1200, `K.radius*` |
| Motion/press §12 | `K.motionCepat/Standar/Lambat` (140/200/260), `K.skalaTekan` 0.96, `K.skalaTekanKetat` 0.93 |
| `AppListGroup/AppListRow` §8 | `KyoraListGroup(label:, baris:, jarakBawah:, lebarMaks:)`, `KyoraListRow(judul:, subjudul:, ikon:, jenis:, nilai:, sakelar:, onSakelar:, onTap:, trailing:)`, jenis `KyoraJenisBaris.navigasi/pilihan/sakelar/aksi/info/merusak` |
| Tombol/chip/input/tab/banner/toast | `KyoraTombol` (+`KyoraJenisTombol`), `KyoraTombolIkon`, `KyoraChip`, `KyoraKolom(galat:)`, `KyoraTabDalam`, `KyoraBannerRingkas/Promo`, `KyoraToast` + `tampilkanToastKyora()` |
| Popup/sheet/navbar/dok | `showKyoraDialog`, `showKyoraSheet` + `KyoraSheetHeader`, `KyoraNavBar`, `KyoraDokAksi` — semua permukaan bar/modal lewat `KyoraSurface` |

Alias lama `K.*` (`kacaTipis`, `sheetSurface`, `text`, `muted`, `rose`,
`gold`, `action`, `pilihanBrush`, dst) dipertahankan memetakan ke token
baru supaya layar lama tidak pecah, ditandai "Deprecated" di doc-comment
(anotasi `@Deprecated` tidak dipakai: ribuan pemakaian lama akan membuat
analyze kotor). Alias `const` = nilai gelap Glass; permukaan yang harus
ikut fallback/terang wajib lewat `KyoraSurface` atau getter dinamis.

### Deviasi dari DESIGN lama + keputusan konflik

- Glass lama `#D9DCE4` 8/12/18% tanpa blur/hairline → putih 7/10/14% +
  hairline putih 12%; bar `#17171D` 82% blur 24, modal 86% blur 32
  (dulu popup/sheet/navbar solid `#141319` tanpa blur). Scrim modal
  hitam 50% (dulu 60%).
- Latar `#1C1A24→#111017` → `#1A1A21→#141419→#0F0F13` + campuran aksen
  4% + glow ≤8% (dulu glow clan 14%/chat 10% tanpa campuran aksen).
- Teks muted `#AAB4C8` → `#BDBFCB` (kontras ≥4.5 di permukaan terburuk).
- Warning rose `#F43F5E` → oranye `#F97316`; `K.rose` sekarang alias
  danger. Destructive `#EF4444` → danger `#DC2626`.
- Tombol utama/pil navbar: gradien `actionFrom` + teks putih → solid
  `accent` + `onAccent` terhitung (aksen terang picker dapat teks hitam).
  `K.primaryBrush` tinggal gradien dekoratif.
- Chip terpilih: `actionFrom` 28% → satu gaya `accentTint` + centang.
  Tab dalam: trek surface1, terpilih surface3 (dulu kaca 8/18%).
- Popup keputusan tidak lagi memakai drag handle (handle khusus sheet);
  tombol bahaya berikon peringatan.
- Padding layar 420–599: 18 → 16; ≥1024: 32 (kelas skill §4).
- Fallback Basic: sakelar "Transparansi" di Pengaturan (persisten
  `kyora_transparansi`) mati, atau `MediaQuery.highContrast`/
  `invertColors` → permukaan solid Basic, tanpa blur/hairline. Flutter
  tidak mengekspos reduced-transparency/battery-saver; sinyal itu belum
  dipakai. Blur maks dua bersamaan (bar + modal) secara desain; jangan
  blur di item daftar/kartu gulir.
- Ikon centang polos belum ada di `KyoraIcons`; chip/baris terpilih
  memakai `checkCircle` sampai glyph baru ditambah owner.

### Light theme — kelayakan jujur

Token terang lengkap di sistem token (teks/permukaan/latar/scrim/accentTint
14%/accentText arah hitam) dan `ThemeController.setBrightness()` +
`K.theme` mengikutinya, **tanpa UI pemilih dan default tetap gelap**.
Belum layak diaktifkan: mayoritas layar masih memakai alias `const`
gelap dan warna hardcoded (poster/scrim/chat/gacha), jadi terang penuh
butuh migrasi semua area ke token dinamis + audit kontras per layar.
Area lain boleh uji token terang lewat `setBrightness(Brightness.light)`.

---


For AI and developers working on Kyora UI (Android, Kotlin, Jetpack Compose).
Read this before writing or editing any UI code. If older code differs, follow this file and the actual theme tokens in `ui/theme/`.

## 0. How to use this file

**Priority when rules conflict:** (1) user safety and no data/video loss, (2) theme tokens in `ui/theme/`, (3) this file, (4) existing code.

| If you are working on… | Read |
|---|---|
| Any UI | §1 Style, §2 Colors, §3 Layout, §4 Type |
| Icons or emotes | §5, §6 |
| Popups, sheets, buttons, lists | §7 |
| Copy | §8 |
| Kyroom / watch party | §9 |
| Before finishing | §10 Anti-patterns, §11 Motion, §12 Checklist |

**Workflow:** reuse a component → use tokens → handle loading, empty and error → check `< 360 dp`, landscape and keyboard open → run the checklist. When you add a new rule, put it in one section only and link to it elsewhere.

## 1. Style
**Dark, rounded, soft glass.**

- **One surface family, many backgrounds.** Cards, rows, chips and inner tabs use translucent greyish-white glass (§2 Glass). Screens may use different backgrounds (§2 Backgrounds) as long as that same glass sits well on them.
- **Glass is for surfaces, not everything.** Page backgrounds, primary buttons, popups, sheets and the nav bar stay solid so there is a clear hierarchy and text stays readable.
- **Round everything** (§3). No sharp corners on any container, image or control.
- **No borders by default.** Separate elements with spacing and fill strength. Only a truly important element may have a border, using the accent shimmer (from `KyoraPrimary`).
- **Accent leads, neutral dominates.** Accent colors always come from `StyleStore` (`KyoraPrimary`, `KyoraAksiIsi`, `KyoraPrimaryBrush`); never hardcode violet.
- **Icon-first clarity.** When an action, status or row reads cleanly with an icon, use one.
- **Custom emotes only.** Never use default OS/Unicode emojis for emotes, reactions or UI icons.
- **Reuse Kyora components and tokens first** (`KyoraAlertDialog`, `KyoraSheet`, `permukaanPopup`, `KyoraIcons`, `LocalKyoraDimens`, `kyoraClickable`).

## 2. Colors

Tokens live in `app/src/main/kotlin/com/kyora/app/ui/theme/Color.kt` and `StyleStore.kt`.

### Base Surfaces & Text
| Token | Value | Use |
|---|---|---|
| `LatarAtas` → `LatarTengah` → `LatarBawah` | `#1C1A24` → `#16151D` → `#111017` | Page background gradient |
| `KyoraSheetSurface` / `KacaDialog` / `WarnaNavBar` | `#141319` | **All** popups, bottom sheets, nav bar (solid) |
| `KyoraCard` / `KyoraKartuTipis` | `Color(0x0DFFFFFF)` | Cards, list rows, subtle tiles |
| `KyoraSecondary` / `KyoraMuted` | `Color(0x1FFFFFFF)` | Secondary buttons, idle chips, sheet info rows |
| `KyoraInput` | `Color(0x1AFFFFFF)` | Text inputs on screens |
| `KyoraKolomPopup` | `Color(0x17FFFFFF)` | Text inputs inside popups (`warnaKolomPopup()`) |
| `KyoraForeground` | `#F5F4F8` | Primary text |
| `KyoraSecondaryForeground` | `#D8D4E4` | Secondary body text |
| `KyoraMutedForeground` | `#A1ADC4` / `#AAB4C8` | Captions, hints, inactive icons |

### Glass (greyish-white)
One tint, `#D9DCE4`, at three strengths. Add these to `Color.kt` before using them; until a screen is migrated, its existing tokens stay.

| Token | Value | Use |
|---|---|---|
| `KacaTipis` | `Color(0x14D9DCE4)` (8%) | Cards, list rows, inner tab track |
| `KacaSedang` | `Color(0x1FD9DCE4)` (12%) | Idle chips, secondary buttons, inputs |
| `KacaKuat` | `Color(0x2ED9DCE4)` (18%) | Selected inner tab, pressed state |

- Translucent fill only: no backdrop blur, no white gradient sheen, no hairline outline.
- Never stack glass on glass more than once (card → chip is the limit).
- Text on glass: `KyoraForeground`, or `KyoraMutedForeground` for captions. Contrast at least 4.5:1.

### Backgrounds
Each area may have its own background. All must be dark enough for the glass above; keep any tint in the top third and fade to `LatarBawah`.

| Area | Background |
|---|---|
| Home, Explore, Schedule, Library, Settings | `LatarAtas` → `LatarTengah` → `LatarBawah` |
| Clan | Base gradient + soft `KyoraGlowTop` at up to 14% |
| Premium | Cool grey `#202128` → `LatarBawah` |
| Chat | Base gradient + soft accent glow at up to 10% |
| Profile, Detail | User banner or poster under a dark scrim (at least 60% where text sits) |

### Accent (Dynamic — Follows Active Theme)
| Token | Default (Kyora) | Use |
|---|---|---|
| `KyoraPrimary` | `#7052E8` | Accent text, active icons, focus cursor (`KyoraRing`) |
| `KyoraAksiIsi` / `KyoraBiruPopup` | `#7052E8` | Solid primary fills, active chips, primary popup buttons |
| `KyoraPrimaryBrush` | `actionFrom` (+6% white top) | Primary CTA buttons, active navbar pill, sheet header icon badge |
| `KyoraPilihanBrush` | `actionFrom` @ 28% | Selected tabs and filter chips |
| `KyoraTagIsi` / `KyoraTagTeks` | `actionFrom` @ 30% / tinted white | Small metadata tags (ONA, Episode, Score) |

### Semantic Status (Fixed — Never Changes With Theme)
| Meaning | Token | Hex | Use | Text / Icon on Fill |
|---|---|---|---|---|
| Success / Online | `KyoraSuccess` | `#22C55E` | Online dot, completed, ready | `#0C1F13` |
| Premium / Reward | `KyoraGold` | `#F5B301` | Premium, Kyrstal, rewards | `#241A00` |
| Warning / Muted / Leave | `KyoraRose` | `#F43F5E` | Warnings, muted/offline state, leave, error text | White |
| Destructive | `KyoraDestructive` / popup danger | `#EF4444` / `#DC2626` | Delete, ban, kick, `bahaya = true` button | White |
| Verified Admin | `KyoraAdminBadge` | `#1D9BF0` | Verified admin badge **only** | White |
| Member Neutral | `KyoraMemberBadge` | `#9C97AC` | Regular member badge | White |
| Info / Community Accent | `#38BDF8` | `#38BDF8` | Optional info tint (never chat, never popup background) | `#08202D` |

- **Chat is accent, not blue:** every icon in chat surfaces uses `KyoraPrimary`. Disabled send icon uses `KyoraPrimary` at `55%`.

- Balance per screen: roughly **75% neutral, 15% active accent, 10% semantic status**.
- One color = one meaning. Never tint whole surfaces just for decoration.

## 3. Shape, Space & Responsiveness

Use `LocalKyoraDimens.current` (`ui/theme/UkuranUi.kt`) for adaptive sizing across `KOMPAK` (`< 360 dp`), `STANDAR` (`360–419 dp`), `LEBAR` (`420–599 dp`), and `TABLET` (`>= 600 dp`).

| Element | Radius | Size / Notes |
|---|---|---|
| Button, chip, nav dock, drag handle | `50%` (`RoundedCornerShape(50)`) | Button min height `48 dp`, chip `32–36 dp` |
| Input, small tile, emote tile | `14–16 dp` | Input `48 dp`, emote tile min `48–54 dp` |
| List row, action row, compact banner | `18 dp` | Min height `48–56 dp` |
| Feature card, promo banner, poster card | `22 dp` / poster `16 dp` | Padding `14 dp` |
| Popup (`permukaanPopup`) | `28 dp` | Max width `420 dp`, outer margin `24 dp` |
| Bottom sheet (`KyoraSheet`) | `30 dp` (top corners) | Scrim black `60%` |

- Space scale: `4, 8, 12, 16, 24` dp.
- Screen horizontal padding: `dimens.paddingLayar` (`12 dp` compact, `16 dp` standard, `18 dp` wide, `24 dp` tablet).
- Bottom safe space: always use `ruangBawahNavbar()` (screens with `KyoraNavBar`) or `ruangBawahAman()` (screens without navbar), plus `safeAreaHorizontal()` for landscape cutouts.
- Minimum touch target: `48 dp` for primary controls, `36–40 dp` minimum for compact circular icon buttons (e.g., popup close `X`).

## 4. Typography

Font: **Plus Jakarta Sans** (`KyoraFont` in `ui/theme/Theme.kt`). Applied globally via `KyoraTypography` and `LocalTextStyle`. Font scale is clamped to `0.85f..1.15f`.

| Role | Style / Size | Weight |
|---|---|---|
| Page headline | `20–23 sp` (`headlineSmall` / `headlineMedium`) | Bold / ExtraBold |
| Section title | `16 sp` | ExtraBold |
| Popup / sheet / row title | `15–15.5 sp` (`titleMedium`) | Bold / ExtraBold |
| Button / action row | `13 sp` (`labelLarge`) | Bold / SemiBold |
| Body | `12.5–14 sp` (`bodySmall` / `bodyMedium`) | Normal / Medium |
| Popup body | `12 sp` (line height `18 sp`) | Normal / Medium |
| Small label / badge | `10.5–11.5 sp` (`labelSmall` / `labelMedium`) | SemiBold / Bold |

- Sentence case. No ALL CAPS.
- Titles: 1 line with `TextOverflow.Ellipsis`. Card body: max 3 lines.
- Always use `kyoraFieldStyle(...)` on `BasicTextField` so inputs never fall back to the system font.

## 5. Icons (Icon-First Rule)

**Use icons wherever an icon fits naturally and improves scan speed.**

### Official Icon Sources
1. **`KyoraIcons`** (`ui/icons/KyoraIcons.kt`) — embedded Material Symbols (rounded, filled, `960×960` viewport). Never add `material-icons-extended`.
2. **`com.kyora.app.ui.components.Icon`** (`ui/components/KyoraKontrol.kt`) — always prefer Kyora's `Icon` wrapper so accent-tinted icons automatically receive `KyoraIkonBrush` while white, muted, and semantic icons stay clean.
3. **Custom feature icon sets** (like `ClanIcons` in `ui/icons/ClanIcons.kt`) — when a needed icon does not exist in `KyoraIcons`, create a crisp custom `ImageVector` (`24 dp` grid, `2 dp` padding, `1.75f` rounded stroke + optional `24%` soft fill, tintable).

### Where Icons Must Be Used
- **Popup & sheet dismiss**: Use a simple `KyoraIcons.Close` (`X`) icon button in the top-right header instead of a bottom `"Close"` text button.
- **Action rows & menus** (e.g., Mute, Unmute, Kick, Copy, Share, Edit, Delete, Settings): Always include a leading icon (`18–20 dp`) matched to the action meaning — never leave action lists as bare text-only bars when an icon clearly represents the action.
- **Quick controls & toggles**: Use icon buttons or compact icon+short-label tiles (e.g., mic, mute/unmute, speaker, chat, leave, fullscreen).
- **Headers & empty/error states**: Use a subtle icon badge (`SheetHeader`, `SectionHeader`, empty state icon `28–36 dp`).
- **Rule of restraint**: Do not spam decorative icons next to static prose or duplicate an icon that is already obvious from context. Always provide a meaningful `contentDescription` on interactive icons (`null` only for purely decorative icons paired with text).

## 6. Custom Emotes & Visual Reactions

**Never use default OS/Unicode emojis** (`🍅`, `❤️`, `🔥`, `⭐`, `⚡`, etc.) for in-app emotes, throwables, reactions, or badges. System emojis look generic, render inconsistently across Android devices, and clash with Kyora's custom dark visual identity.

### Rules for Emotes & Interactive Effects
- **Build custom Kyora artwork**: Draw emotes using custom Jetpack Compose `Canvas` illustrations, multi-path `ImageVector`s, or curated custom vector drawables tailored to Kyora's palette and rounded geometry.
- **Cohesive styling**: Consistent visual weight, clean silhouettes readable at both `20–24 dp` (picker tile) and `32–40 dp` (flying/impact animation), soft highlights tuned for dark surfaces (`#141319` / `#16151D`), and matching particle/impact tint colors.
- **Group contextual quick actions with emotes**: When a member/interaction popup combines emotes with quick member actions (for example, **Kyroom member popup**):
  - Place quick member controls like **Mute / Unmute** (`KyoraIcons.VolumeOff` / `IkonMicOff`) right inside or directly aligned with the compact emote/quick-action header/bar using clean icon controls rather than burying them as plain text-only rows.
  - Keep host/destructive moderation actions (e.g., *Mute for everyone*, *Remove from room*) clearly separated with icons and semantic colors (`KyoraRose` / `#DC2626`).
  - Dismiss the popup via a **simple top-right `X` icon** (`KyoraIcons.Close`), never a full-width bottom `"Close"` button.

## 7. Components

### Popup (`KyoraAlertDialog` & `Modifier.permukaanPopup()`)
**All popups use one consistent dark surface: solid `KyoraSheetSurface` (`#141319`).**

- **Never recolor or tint the popup background by type** (no `#182734`, `#162821`, `#2F2616`, `#2F1821`, or `lerp(KyoraSheetSurface, typeColor, ...)`). Every popup matches Kyora's navbar and sheet surface (`#141319`) so the whole app feels unified.
- **Only exception**: Gacha popups may use `Modifier.permukaanGacha(shape, rarityColor)`, which keeps `KyoraSheetSurface` as its base with a subtle rarity gradient (`12%` → `2%`).
- **Express intent through content, not container tint**:
  - Default action: `KyoraBiruPopup` / `KyoraAksiIsi` primary button.
  - Danger / destructive (`bahaya = true`): `#DC2626` confirm button, `KyoraRose` warning icon/text.
  - Premium / reward: `KyoraGold` button (`#241A00` text) and gold icon accent.
  - Info / success: semantic icon tint (`KyoraSuccess`, `#38BDF8`, or `KyoraPrimary`; chat is always `KyoraPrimary`) inside the standard `#141319` popup.
- **Close button rule**:
  - **Dismiss-only / info / action popups** (no Confirm/Cancel decision, e.g., Kyroom member popup, Room chat popup, details): Put a **simple `X` icon button** (`KyoraIcons.Close`, `18 dp` inside a `36–40 dp` circle with `KyoraSecondary` or transparent background) in the top-right corner aligned with the title. **Do not** put a bottom `"Close"` pill button.
  - **Decision popups** (Confirm / Cancel, Leave, Delete): Use `KyoraAlertDialog` with `dismissButton` (`KyoraSecondary`) and `confirmButton` (`KyoraBiruPopup` or `#DC2626` when `bahaya = true`).
- **Structure**: `KyoraDragHandle()` at top → header row (optional icon + title + optional top-right `X`) → concise body/controls → action buttons (only if needed).
- **Scrim**: `Color.Black.copy(alpha = 0.6f)`. No blur on popup backgrounds.

```kotlin
// Standard popup header with simple X close icon
Row(
    Modifier.fillMaxWidth(),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.SpaceBetween,
) {
    Text(
        title,
        color = KyoraForeground,
        fontSize = 15.sp,
        fontWeight = FontWeight.Bold,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        modifier = Modifier.weight(1f),
    )
    Box(
        Modifier
            .size(36.dp)
            .clip(CircleShape)
            .background(KyoraSecondary)
            .kyoraClickableTight(onClick = onDismiss),
        contentAlignment = Alignment.Center,
    ) {
        Icon(KyoraIcons.Close, "Close", tint = KyoraForeground, modifier = Modifier.size(18.dp))
    }
}
```

Floating overlays on live content follow §9.1.

### Bottom Sheet (`KyoraSheet`)
- Solid `KyoraSheetSurface` (`#141319`), `30 dp` top corners, `KyoraDragHandle()`, scrim black `60%`.
- Use `SheetHeader(title, subtitle, icon)` for consistent icon badge + title alignment.
- Always keep `imePadding()` for sheets containing inputs, and pass `tinggiMaks` (e.g., `0.5f–0.75f`) for long scrollable lists.

### Cards & Rows
```kotlin
Row(
    Modifier
        .fillMaxWidth()
        .clip(RoundedCornerShape(18.dp))
        .background(KacaTipis)
        .kyoraClickable(onClick = onClick)
        .padding(horizontal = 12.dp, vertical = 10.dp),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(10.dp),
) {
    // Leading icon or avatar, title + 1-line subtitle, trailing action/chevron
}
```

### Buttons
| Type | Fill | Text / Icon |
|---|---|---|
| Primary | `KyoraPrimaryBrush` (`KyoraAksiIsi`) | White |
| Secondary | `KacaSedang` | `KyoraForeground` |
| Premium / Reward | `KyoraGold` | `#241A00` |
| Danger | `#DC2626` | White |
| Icon-only close / utility | `KyoraSecondary` or transparent | `KyoraForeground` / `KyoraMutedForeground` |
| Text-only | Transparent | `KyoraTagTeks` or `KyoraPrimary` |

- Use `com.kyora.app.ui.components.Button` so primary buttons automatically get `KyoraPrimaryBrush`.
- One primary button per visual area.
- Disabled: `KyoraSecondary` fill with `KyoraMutedForeground` text/icon.
- Loading: compact spinner inside the button without changing its width.

### Inputs & Chips
- Screen inputs: `KacaSedang`, transparent borders, `KyoraPrimary` cursor/focus label.
- Popup inputs: `warnaKolomPopup()` (`KyoraKolomPopup`, transparent borders).
- Selected filter chip: `KyoraPilihanBrush` or `KyoraAksiIsi`. Idle: `KacaSedang`.

### Banners
- **Compact status banner** (e.g., `OfflineBanner`): single row, `16 dp` radius, solid `KacaDialog` (`#141319`), `30 dp` icon badge + short message + `KyoraIcons.Close` dismiss icon.
- **Promo / feature banner**: the only accent-tinted glass surface, `22 dp` radius, soft horizontal gradient (`color.copy(alpha = 0.18f)` → `color.copy(alpha = 0.04f)`), no border, `14 dp` padding, height `88–112 dp`, artwork on the right never behind text.

### Navigation & Headers
- **Nav bar (`KyoraNavBar`)**: floating pill dock, solid `WarnaNavBar` (`#141319`). Active tab expands smoothly into a `KyoraPrimaryBrush` pill with white icon + label; inactive tabs show `KyoraMutedForeground` icon only.
- **Where the nav bar shows**: only on the five main tabs (Home, Explore, Schedule, Library, Profile; `Routes.MAIN`). Every other screen (Clan, Premium, Detail, Settings, Chat, …) has **no bottom nav bar** and no nav-bar-like dock under inner tabs.
- **Inner tabs** (e.g., Clan: Daftar Clan / Clan Saya / Gacha; Premium tabs): one pill-shaped segmented control under the header. Track `KacaTipis`, selected `KacaKuat`, `50%` radius, label only. Use `ruangBawahAman()` for bottom space.
- **Headers**: don't repeat the screen title if the screen context is already obvious.

### Action dock (show / hide)
For screens with 3 or more related actions (reader, player, detail, downloads). Never on screens with inner tabs (Clan, Premium): put their actions in the header or a `KyoraSheet`.
- One floating pill dock that looks like `KyoraNavBar`: solid `WarnaNavBar`, `50%` radius, no border.
- Hides on scroll down, shows on scroll up or a single tap on content. Always visible at the top and end of a list, and while TalkBack is on.
- Slide + fade, `180-220 ms`. Content padding stays fixed so nothing jumps.
- At most 5 slots: icon only, active slot expands with its label. Extra actions go into a `KyoraSheet` behind a "More" slot.
- The main nav bar follows the same show/hide behaviour. Never stack two docks.
- Back and close stay where they are; they do not move into the dock.

### Premium
Simple and calm; the content sells it, not effects.

- Cool grey background (§2), one `22 dp` `KacaTipis` status card at the top.
- Plans are `KacaTipis` rows: name, duration, price. Selected row: accent at 20% fill plus a check icon, no border.
- Benefits are one plain list (icon + one line), not a grid of tinted boxes.
- One primary button. `KyoraGold` only for the crown icon and the premium badge.
- No shimmer, sparkles, glow, outlines or hardcoded purple. Unlock celebrations keep the standard popup surface.

### No missing controls
- A global action (mode switch: Anime, Donghua, Manga, Manhwa, Manhua) must be reachable from Home and from every screen whose content depends on the mode.
- Every mode has the same controls. If an action does not apply to a mode, replace it or explain why; never leave a button that does nothing.
- Before finishing, open each mode and each signed-in / signed-out state and confirm every action still exists.

### Chat & Member Lists
- Use `LocalKyoraDimens` for avatar & slot sizes (`chatAvatar`, `chatAvatarSlot`) so framed avatars, wings, crowns, and voice ripples never get clipped.
- Never `clip` rows or grid cells that contain framed avatars (`BingkaiAvatar`) or `GelombangSuara`.

### Dropdowns
- Single `KyoraCard` container. Trailing chevron rotates smoothly (`180 ms`) when open, expanding options cleanly inside the same container.

### States
| State | Presentation |
|---|---|
| Loading | Solid/subtle skeleton matching exact content geometry (`KyoraSkeleton` / `ListSkeletons.kt`) |
| Empty | Relevant icon (`28–36 dp`), 1 clear line, 1 optional action button |
| Error | Clear reason + `Try again` button with refresh icon |
| Toast | Concise 1-line message |

## 8. Copy & Words
Use **clear, direct English** (or match the screen's established language consistently — never mix random languages on the same control).

| Write | Not |
|---|---|
| `Claim` | `Claim your amazing reward now!` |
| `Send gift` | `Submit` |
| `Not enough Kyrstal` | `Insufficient balance detected` |
| `Limit reached. Try again after 00:00.` | `Oops! Something went wrong` |

## 9. Kyroom (Voice Room & Watch Party)

### 9.1 Floating chat popup
When a popup is used alongside live content (such as **Kyroom chat** while watching nobar or viewing avatars/emotes):
- **Keep it compact and non-blocking**: Anchor a solid `permukaanPopup()` (`#141319`) floating panel at the bottom (`~280–300 dp` height, `maxWidth 340 dp`, `imePadding()`, `navigationBarsPadding()`) without a full-screen dark scrim so the video, avatars, voice ripples, and flying emotes above remain visible and interactive.
- **Animate cleanly**: Enter/exit with subtle vertical slide + fade (`150–200 ms`).
- **Unread counter badge only (no intrusive auto-open)**: When new messages arrive while the chat overlay is closed, show only a compact circular counter badge (`1`, `2`, …, `99+` in `KyoraRose` with white bold `10 sp` text, min `18 dp`) on the Chat icon button (and minimized room bar). Clear the counter to `0` immediately when the user opens the chat panel.

**Dragging**
- Drag from the handle or header only, so the message list still scrolls.
- The card never leaves the screen or covers the status bar.
- Double tap the header to return it to the bottom center.
- Position is kept while the user stays in the room; it resets on screen size change and on a new room.
- The Kyroom mini player and minimized room bar are draggable too (`Modifier.bisaDiseret`); they stay on screen.
- While the keyboard is open, ignore the vertical offset so the input stays visible.

### 9.2 Watch party playback

Roles: **Host** owns the room. **Controller** drives the video (the host, or a stand-in). **Viewer** follows.

| Event | Behavior |
|---|---|
| Host minimizes inside Kyora | Video continues in the mini player; host stays controller |
| Host turns the screen off | Host video pauses; control moves to the longest-present member with the room open; others keep watching |
| Anyone leaves the app (home, recents, swipe away) | Same as tapping Leave: the session closes on that device; host transfers if needed; the last member closes the room |
| Kyora opens another screen (photo picker, share, link) | Not "leaving the app": session stays |
| Nobody has the room open | Server pauses at the current position |
| Host returns | Jump to the room position first, then take control back. Never send the old position |
| Viewer turns the screen off | Own video pauses; voice stays connected |
| Viewer returns | Seek to the room position and follow play/pause; no reload |
| PiP window | Counts as still in the app |
| Someone buffers | Only that device waits; nobody else is paused |
| Host leaves the room | Longest-present member becomes host |
| Member becomes the new host | Voice-only mode ends and video controls appear |
| Connection silent for 60 s | Member is removed; host transfers if needed |
| Episode changes while a viewer uses the mini player | Mini player pauses; the new episode loads when Kyroom is opened |

**Never reload** when the episode and server are unchanged: reuse the resolved source (`KyroomSesi.sumberNobar`) and the loaded media. Reload only for a new episode, another server or quality, subtitle change, retry, or an expired link.

**Sync**
- Play, pause, speed change, or a jump over `3 s` is a command: seek if drift exceeds `1.5 s`.
- Routine host heartbeats are not commands: correct only drift over `3.5 s`, at most once every `10 s`.
- Send `playWhenReady` (intent), never `isPlaying` (false while buffering).

## 9.3 Cosmetics & announcements

- Retired Mythic borders (not in gacha, owners keep them): `gm001`–`gm005`. The animal Mythics `mh001`–`mh010` were removed.
- Gacha Mythic borders (`mh011`–`mh020`): no animals. Cosmic, elemental and holy-weapon themes (Eclipse, Celestial Throne, Thunder, Ice, Singularity, Sky Swords, Divine Lotus, Arcane Seal, Hellfire, Cosmic Orbit). Each has its own motion. Draw parts once to cached bitmaps and only rotate, scale or fade them per frame. Loop frequencies are whole numbers.
- Clan medal ornaments: one distinct motion per 50-level style, more elements per rank, one dot per level, a unique form at Lv 1000 (the cap). No cogwheels. Ornaments reach up to `1.75×` the medal radius over a faceted metal crest; the badge reserves that space.
- Announcement photos: show the whole image with `18 dp` corners, tap opens a full-screen preview with zoom.

## 10. Anti-Patterns (No AI Slop)
- No per-type tinted popup backgrounds (`#182734`, `#2F1821`, `#1F1B32`, etc.) — popups stay solid `KyoraSheetSurface` (`#141319`).
- No bottom `"Close"` pill button on dismiss-only popups — use a simple top-right `X` (`KyoraIcons.Close`).
- No default OS/Unicode emojis as UI icons or in-app emotes — use `KyoraIcons` or custom-drawn Kyora emotes/vectors.
- No plain text-only action bars when a clear icon belongs there.
- No rainbow or purple-to-pink gradients; no decorative glow/blur on regular cards.
- No nested card-inside-card-inside-card stacks.
- No bottom nav bar outside the five main tabs.
- No "everything is glass": no translucent popups, sheets, nav bar or primary buttons.
- No heading-plus-subtitle filler on every section, and no stat or badge that carries no information.
- No rows of loose buttons over content when an action dock fits.
- No feature that exists but has no visible entry point.
- No `Modifier.border` on normal cards/popups (important elements only, see §1), and no `kacaCair` / `kacaCairTipis` / `kacaCairDatar` / `kilapAnime` on standard UI surfaces.
- No filler marketing words (*"Unlock"*, *"Elevate"*, *"Seamless"*).
- Note: Avatar frames, badges, and gacha cosmetics are user content, not UI borders.

## 11. Motion & Performance
- Transitions: `140–260 ms` (snappy, never sluggish).
- Press feedback: use `Modifier.kyoraClickable` (`0.96f` spring) or `kyoraClickableTight` (`0.93f` for chips/icon buttons).
- One-shot entrance: `Modifier.masukHalus(kunci, urutan)`.
- Loop animations: share `rememberFaseHiasan(periodeMs)`. Never allocate a new `rememberInfiniteTransition` inside list items.
- Read animation state in the draw phase (`graphicsLayer`, `drawWithContent`, `Canvas`) to avoid recomposition per frame.
- Long lists: `LazyColumn` / `LazyRow` / `LazyVerticalGrid` with stable `key`.
- Target steady `60 fps` on low-end Android phones.

## 12. Final Checklist
- [ ] All popups and bottom sheets use solid `KyoraSheetSurface` (`#141319`) — no per-type colored popup backgrounds (except `permukaanGacha`).
- [ ] Dismiss-only popups use a simple top-right `X` (`KyoraIcons.Close`), never a bottom `"Close"` button.
- [ ] Icons (`KyoraIcons` / custom `ImageVector`) are used wherever they clarify actions, rows, headers, or toggles.
- [ ] Zero default OS/Unicode emojis — emotes and reactions use custom Kyora vector/Canvas artwork.
- [ ] Accent colors come from `StyleStore` tokens (`KyoraPrimary`, `KyoraAksiIsi`, `KyoraPrimaryBrush`), never hardcoded violet.
- [ ] No borders/outlines on standard cards, rows, or popups.
- [ ] One primary button per area; touch targets meet minimum size.
- [ ] Uses `LocalKyoraDimens` and safe bottom/horizontal insets; looks clean on `< 360 dp` (`KOMPAK`) through `TABLET`.
- [ ] Live/room chat popups stay compact and non-blocking (no full-screen scrim) with an unread counter badge that clears on open.
- [ ] Loading, empty, and error states exist.
- [ ] 3+ related actions use the action dock (§7), except on screens with inner tabs.
- [ ] Surfaces use the glass tokens; text stays readable on that screen's background.
- [ ] No bottom nav bar outside `Routes.MAIN`.
- [ ] Every container and image has rounded corners (§3).
- [ ] Every action is reachable in all five modes, including mode switch from Home.
- [ ] Draggable overlays stay on screen and work with the keyboard open (§9.1).
- [ ] Watch party changes follow §9.2: no reload on return, pause when nobody watches.
- [ ] Chat icons use `KyoraPrimary`.
