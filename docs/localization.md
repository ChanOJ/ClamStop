# Localization glossary

Terms chosen for the app (`Sources/SleepSteward/Localization/<lang>.lproj`) and the website
(`src/strings/<lang>.json` of ChanOJ/SleepSteward-site). Use them for every new string; change a term only everywhere at
once. Reasons for single entries live as `/* … */` comments above them in the `.strings` files
(JSON has none: the reasons for the site are summed up here).

From the translation reviews of 2026-11-30 (app: 57 fixes; site: 147 fixes). Rules that apply to
every language are below and in `AGENTS.md` ("Localization"). Website review of 2026-12-10 (SEO
terms, 104 fixes): search terms go in titles, meta descriptions, h1 and guide links; body text and
interface names keep the app's terms.

## Format and tooling

- Keys are the English strings of the code, one table per language in
  `Sources/SleepSteward/Localization/<lang>.lproj` (`.strings`; `.stringsdict` for counts that can be
  1; `InfoPlist.strings`). No String Catalog: the Command Line Tools cannot compile one.
- `scripts/localization.py` builds, reads the keys the compiler writes and reports missing,
  unused or broken translations; CI fails on any of them. A plain `String` shown in the UI is
  invisible to it (use `String(localized:)`); so are strings compiled only for the Store edition
  (`#if APPSTORE`).
- Terms follow macOS in each language (System Settings names from its `.loctable` files).
- UI and website: English, German, Spanish, French, Japanese, Simplified Chinese.
- Check the fit with `scripts/screenshots.sh --all <folder>` (every window and language).

## Every language

- Agent and app states (Idle, Working now, Finishing, Not running) are shared by AI agents and
  apps, and the watched list also holds commands: use invariable wording, no gender agreement.
- Journal events are dated events: noun phrases or a past form, the same within one language.
- Interface names go between straight quotes (characters: global agent rules).
- The maintainer is never named or gendered ("Buy me a coffee", thanks).
- Local second opinions (Ollama) often contradict macOS's own wording: macOS's term wins.

## French (vous)

| Concept | Use | Avoid |
|---|---|---|
| Sleep | Veille, mettre en veille | |
| Sleep Now | Suspendre l'activité | Mettre en veille (to check against the Apple menu: "Suspendre d'activité"?) |
| Hibernate | Hibernation | |
| Stay awake | Rester / maintenir en éveil in the app's interface; allumé in marketing texts (`brand.md`) | éveillé (agrees in gender) |
| Lid | Capot | |
| On power adapter | Sur secteur | |
| Mount / unmount a disk | Monter / démonter (Utilitaire de disque) | Éjecter (removes the disk) |
| Session locked (journal, the user's choice over "screen") | Session verrouillée / déverrouillée | Écran verrouillé |
| Journal causes | menu Pomme, inactivité, retour en veille, bouton d’alimentation, clavier, souris ou trackpad, maintenance | |
| Login Items & Extensions | Ouverture et extensions | Éléments de démarrage |
| Working now / Idle / Finishing | En activité / En attente / Se termine | Au travail, travaille |
| Not running | À l'arrêt | Non ouverte |
| Thermal levels | Mac tiède, chaud, très chaud, trop chaud | |
| Buy me a coffee | Offrir un café | |
| Hooks | Hooks (English term) | |
| Time in the menu bar | %lld h %lld ("1 h 30") | |
| Keychain dialog button | « Toujours autoriser » (macOS's own label) | Always Allow (untranslated) |

## German (du)

| Concept | Use | Avoid |
|---|---|---|
| Sleep | Ruhezustand | ruhen, ruhte (literary) |
| Hibernate | Tiefschlaf | Ruhezustand (collides with Sleep) |
| Sleep journal | Ruheprotokoll | Schlafprotokoll |
| Battery | Batterie, Batteriebetrieb | Akku (except the website's hibernation guide title, link and meta description: the search term) |
| External monitor (website titles, h1) | externer Monitor; zugeklappt for lid closed | |
| Compounds with the app name | Sleep-Steward-Einstellungen, Sleep-Steward-Menü | Sleep Steward-Menü |
| Disk | Datenträger | Festplatte |
| Mount / unmount a disk | Aktivieren / Deaktivieren (Festplattendienstprogramm) | Mounten |
| Session locked (journal) | Sitzung gesperrt / entsperrt | Bildschirm gesperrt |
| Journal causes | Apple-Menü, Inaktivität, Ein-/Ausschalter, Tastatur, Maus oder Trackpad, Wartung | |
| Save | Sichern | |
| Do what macOS does | Wie macOS | Wie macOS verfahren |
| Open at Login | Bei der Anmeldung öffnen | Bei Anmeldung öffnen |
| Applications folder | „Programme" | |
| Working now / Idle / Finishing | Aktiv / Inaktiv / Wird abgeschlossen | Schließt ab |
| Minutes | min | m (reads as metres) |
| Buy me a coffee | Spendier mir einen Kaffee | |
| Developer account | Developer-Account | Entwickler (generic masculine) |
| Subject of a label | der Mac | er (no antecedent in a label) |
| Keychain dialog button | „Immer erlauben“ (macOS's own label) | Always Allow (untranslated) |

## Spanish (tú)

| Concept | Use | Avoid |
|---|---|---|
| Sleep | Reposo, entrar en reposo | No reposar (reads as an order) |
| Stay Awake | Mantener activo | Mantener despierto |
| Awake in marketing text (website meta) | encendido, beside activo | |
| External monitor (website titles, h1) | monitor externo; pantalla externa in body text and UI names | |
| Battery drains in sleep (website titles) | se descarga en reposo | se agota (body text only) |
| Wake | Reactivar, reactivación | encendido (the Mac is not off) |
| Sleep journal | Registro de reposo | diario |
| Mount / unmount a disk | Montar / desmontar | Expulsar (removes the disk) |
| Session locked (journal) | Sesión bloqueada / desbloqueada | Pantalla bloqueada |
| Journal causes | menú Apple, inactividad, botón de encendido, teclado, ratón o trackpad, mantenimiento | |
| Working now / Idle / Finishing | En actividad / Sin actividad / Terminando | En reposo (means asleep) |
| Not running | No se ejecuta | No está abierta |
| Keyboard shortcuts | Funciones rápidas de teclado | Atajos de teclado |
| Login Items & Extensions | Ítems de inicio y extensiones | Elementos de inicio |
| About | Acerca de | Información |
| Welcome | Te damos la bienvenida | Bienvenido |
| Done | Aceptar (to check against macOS: "OK" or "Listo"?) | |
| Quotes | straight `"` | « », “ ” |
| Keychain dialog button | “Permitir siempre” (macOS's own label) | Always Allow (untranslated) |

## Japanese

| Concept | Use | Avoid |
|---|---|---|
| Sleep | スリープ | |
| Hibernate | ハイバネーション | 休止状態 |
| Stay Awake | スリープ防止 | 起きたまま |
| Wake | 復帰 | スリープ解除 |
| Lid | ふた | 蓋 |
| Clamshell mode (website) | クラムシェルモード; Apple's name クローズドディスプレイモード once, in the external monitor guide | |
| External display | 外部ディスプレイ | 外部モニタ |
| App | アプリ | App |
| Login Items & Extensions | ログイン項目と機能拡張 | 拡張機能 |
| Working now / Idle / Finishing | 作業中 / 待機中 / まもなく完了 | 処理中 |
| Note (Diagnostics level) | 情報 | メモ |
| Journal events | plain past た form (ふたを閉じた) | |
| Mount / unmount a disk | マウント / マウント解除 | |
| Session locked (journal) | セッションがロックされた / ロックが解除された | 画面がロックされた |
| Journal causes | Appleメニュー, 一定時間操作なし, 電源ボタン, キーボード、マウス、またはトラックパッド, メンテナンス | |
| Punctuation | full-width ？ and （ ）; quotes `"` or 「 」, not mixed in one sentence | “ ” |
| Keychain dialog button | 「常に許可」(macOSのダイアログのラベル) | Always Allow (untranslated) |

## Simplified Chinese (你)

| Concept | Use | Avoid |
|---|---|---|
| Sleep / Hibernate | 睡眠 / 休眠 | |
| App | App | 应用 |
| Copy / Save / OK | 拷贝 / 存储 / 好 | 复制 / 保存 |
| Screen plugged in | 连接了显示器 | 接有显示器, 接入显示器 |
| External display | 外接显示器 | 外部显示器 |
| Mount / unmount a disk | 装载 / 卸载 | 挂载 |
| Session locked (journal) | 会话已锁定 / 已解锁 | 屏幕已锁定 |
| Journal causes | 苹果菜单, 闲置, 电源按钮, 键盘、鼠标或触控板, 维护 | |
| Lid closed | 合盖 (titles, headings); 合上盖子 only in running sentences | 合上机盖 |
| Built-in display | 内建显示器 | 内建屏幕 |
| Battery drains in sleep (website h1, FAQ) | 掉电; 耗电 in meta title and description | 电池会耗电 |
| Clamshell mode | 合盖模式 | |
| Days (weekdays) | 星期 | 日期 (calendar dates) |
| Working now / Idle / Finishing | 工作中 / 空闲 / 即将结束 | 活动中 |
| Note (Diagnostics level) | 提示 | 注意 (means caution) |
| Time Machine | 时间机器 | |
| Agent hooks | 钩子 | hook (but the command /hooks) |
| Keychain dialog button | “始终允许”(macOS 自带的按钮标签) | Always Allow (untranslated) |

## Open points

- fr: Apple menu item "Suspendre d'activité" against the app's "Suspendre l'activité".
- es: "Aceptar" for Done; macOS may say "OK" or "Listo".
- No native-speaker reading yet for de, es, ja and zh-Hans (app and website).
- To check against macOS or Apple's sites (website review, 2026-12-10): de "Anmeldeobjekte &
  Erweiterungen" and "Apple Chip"; es "notarizadas" (developer.apple.com/es); zh 登录项与扩展;
  zh 节省电池 against 节省电量 (app and site together); search volumes of zh 掉电 against 耗电 and
  ja 外部ディスプレイ against 外部モニター.
- ja (README review, 2026-12-10): the website's FAQ questions "...スリープさせないには？" read better
  as "...スリープさせないようにするには？", as `README.ja.md` now writes them.
