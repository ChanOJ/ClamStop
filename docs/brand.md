# Sleep Steward: brand messaging

Validated on 2026-12-01. The single source for every public text about Sleep Steward: change it here
first, then every surface that uses it (section 10). English is the source; French is the
reference translation. Other languages follow [localization.md](localization.md).

Not applied everywhere yet (2026-12-01). Aligned: the website's sources (published with 1.1.0),
the README, the app's texts, the GitHub description and topics, the Homebrew tap, mach73.eu, and
the App Store subtitle and promotional text. To do: the App Store description and keywords, with
1.1.0. Remove this paragraph once every surface of section 10 is aligned.

## 0. Positioning

**Idea:** you decide when your MacBook stays awake and when it sleeps.

**Order, always:** 1. stay awake while there is work, 2. sleep when it is done or when the lid
closes, 3. spare the battery and stay safe.

**Voice**

- Both sides, awake first. Never "a lid sleep app", never "a keep awake app" only.
- French: "allumé" rather than "en éveil" wherever it reads as well.
- Sleep on lid close and hibernation are choices: say they "can" happen, to show they are
  optional and configurable.
- Plain words. "Clamshell" belongs in keywords and explanations, not in headlines.
- No superlative, no "the only app", no competitor name.
- No claim about macOS versions. The "Since macOS 26 Tahoe" sentence is retired: false as worded.
- Staying awake with the lid closed is always bounded by safety guards (power adapter by default).
- Neutral, inclusive wording; address the reader directly.
- Search words go in titles and descriptions (tab title, meta, guides: sections 1, 7 and 7b).
  The headlines that carry the why (slogan and rotating headlines, section 2) never change for
  search engines (owner's rule, 2026-12-12).

## 1. Browser tab title (website)

Carries the words people search for ("keep awake", "lid closed"), awake first (changed on
2026-12-10 for search engines; was "your MacBook awake or asleep, on your terms").

- EN: `Sleep Steward: keep your MacBook awake, or asleep when the lid closes`
- FR: `Sleep Steward : gardez votre MacBook allumé, ou en veille capot fermé`

## 2. Headlines

**Slogan** (main heading, social image, any one-line catchphrase):

- EN: Awake while there's work. Asleep when it's done.
- FR: Allumé tant qu'il y a du travail. En veille quand c'est terminé.

**Rotating headlines**, after the slogan, in this order (the website's hero and the mach73.eu
card show them in turn, with a fade, the slogan first):

| EN | FR |
|---|---|
| Close the lid. Your AI agent keeps working. | Fermez le capot. Votre agent IA continue de travailler. |
| Export a video. Your Mac sleeps when it's done. | Exportez une vidéo. Votre Mac se met en veille quand c'est fini. |
| Close the lid. Your Mac goes to sleep. | Fermez le capot. Votre Mac se met en veille. |
| Put it away for days. The battery stays charged. | Rangez votre Mac plusieurs jours. La batterie reste chargée. |

## 3. Lead (approved, unchanged)

- EN: Fine-tune how your MacBook sleeps when you close the lid, plug in an external screen, or
  leave long tasks running.
- FR: Réglez finement la mise en veille de votre MacBook quand vous fermez le capot, branchez un
  écran externe ou laissez tourner de longues tâches.
- DE: Lege genau fest, wie dein MacBook in den Ruhezustand wechselt, wenn du den Deckel schließt,
  einen externen Bildschirm anschließt oder lange Aufgaben laufen lässt.
- ES: Ajusta con precisión cómo entra en reposo tu MacBook al cerrar la tapa, conectar una
  pantalla externa o dejar tareas largas en marcha.
- JA: ふたを閉じたとき、外部ディスプレイを接続したとき、時間のかかる処理を実行したままにするときのMacBookのスリープ動作を細かく設定できます。
- ZH: 精细调整 MacBook 在合盖、连接外接显示器或让耗时任务持续运行时的睡眠方式。

Every language is also the app's About tagline (`WelcomeView.swift`): change both together.

## 4. Short descriptions

**One line** (80 characters at most: Homebrew, directories, lists; "MacBook", as Homebrew
refuses "Mac" in a cask description):

- EN: `Keep a MacBook awake while work runs, and put it to sleep afterwards`
- FR: `Garde un MacBook allumé pendant le travail, puis le met en veille`

**Two lines** (160 characters at most: meta description, GitHub description, link previews):

- EN: `Free, open source Mac menu bar app: your MacBook stays awake while work runs, can sleep when you close the lid, and hibernate to spare the battery.`
- FR: `App gratuite et open source : votre MacBook reste allumé pendant le travail, peut se mettre en veille capot fermé, et hiberner pour préserver la batterie.`

## 5. Summary

### English

Keep your Mac awake while there is work to do: from the menu bar, for a set time or until a time
of day, or while AI agents, chosen apps or commands work. With the lid closed, it goes to sleep
once they are done.

With nothing to wait for, closing the lid can put the Mac to sleep, even with an external
display plugged in. Rules can decide otherwise, according to the power adapter, the screen and
the time.

After the delay you choose, a sleeping Mac can hibernate and stop drawing power, which spares
the battery. With the lid closed, safety guards watch the heat, the power adapter and the
battery.

### French

Gardez votre Mac allumé tant qu'il y a du travail : depuis la barre des menus, pour une durée
choisie ou jusqu'à une heure précise, ou pendant que des agents IA, des apps ou des commandes
choisies travaillent. Capot fermé, il se met en veille quand tout est terminé.

Quand il n'y a rien à attendre, fermer le capot peut mettre le Mac en veille, même avec un écran
externe branché. Des règles peuvent en décider autrement, selon l'adaptateur secteur, l'écran et
l'heure.

Après le délai de votre choix, un Mac en veille peut passer en hibernation et ne plus rien
consommer, ce qui préserve la batterie. Capot fermé, des protections surveillent la chaleur, le
secteur et la batterie.

## 5b. Short summary (README)

After the lead (3), with one paragraph on the offer (owner's request, 2026-12-09). German, Spanish,
Japanese and Chinese added on 2026-12-10 for the translated READMEs (no native-speaker reading yet).

### English

Your Mac stays awake while AI agents, apps or commands work, or for as long as you choose, then
can sleep once they are done. Closing the lid can put it to sleep, even with an external display,
and a sleeping Mac can hibernate to spare the battery. Rules and safety guards (heat, power
adapter, battery) handle the rest.

One app for what usually takes several. Free, with every feature, and it will stay free.

### French

Votre Mac reste allumé pendant que des agents IA, des apps ou des commandes travaillent, ou aussi
longtemps que vous le choisissez, puis peut se mettre en veille quand tout est terminé. Fermer le
capot peut le mettre en veille, même avec un écran externe, et un Mac en veille peut passer en
hibernation pour préserver la batterie. Des règles et des protections (chaleur, secteur,
batterie) s'occupent du reste.

Une seule app pour ce qui en demande d'habitude plusieurs. Gratuite, avec toutes ses fonctions, et
elle le restera.

### German

Dein Mac bleibt wach, solange KI-Agenten, Apps oder Befehle arbeiten, oder so lange du willst, und
kann danach in den Ruhezustand wechseln. Beim Zuklappen kann er in den Ruhezustand gehen, auch mit
externem Bildschirm, und ein Mac im Ruhezustand kann in den Tiefschlaf wechseln, um die Batterie
zu schonen. Regeln und Schutzfunktionen (Wärme, Netzteil, Batterie) erledigen den Rest.

Eine App für das, wofür es sonst mehrere braucht. Kostenlos, mit allen Funktionen, und das bleibt
so.

### Spanish

Tu Mac sigue activo mientras trabajan agentes de IA, apps o comandos, o durante el tiempo que
elijas, y luego puede entrar en reposo cuando terminan. Cerrar la tapa puede ponerlo en reposo,
incluso con una pantalla externa, y un Mac en reposo puede hibernar para ahorrar batería. Las
reglas y las protecciones (temperatura, adaptador de corriente, batería) se encargan del resto.

Una sola app para lo que normalmente requiere varias. Gratis, con todas sus funciones, y seguirá
siendo gratis.

### Japanese

AIエージェント、アプリ、コマンドが作業している間、または好きなだけMacのスリープを防ぎ、作業が終わったらスリープさせることができます。外部ディスプレイを接続していても、ふたを閉じたらスリープさせることができ、スリープ中のMacはハイバネーションしてバッテリーを節約できます。あとはルールと保護機能（温度、電源アダプタ、バッテリー）が引き受けます。

ふだんは複数のアプリが必要なことを、ひとつのアプリで。すべての機能を無料で使えて、これからも無料です。

### Simplified Chinese

在 AI 代理、App 或命令工作时，或在你选择的时长内，你的 Mac 会保持唤醒，完成后可以进入睡眠。合上盖子可以让它进入睡眠，即使连接了外接显示器也一样；睡眠中的 Mac 还可以休眠，以节省电池。其余的交给规则和保护措施（温度、电源适配器、电池）处理。

一个 App 就能做到通常要好几个 App 才能做的事。免费，包含全部功能，并将一直免费。

## 6. Description: summary, then features in this order

| # | Feature (EN) | Feature (FR) | Lite |
|---|---|---|---|
| 1 | Stay Awake when you need it | Allumé quand vous en avez besoin | yes, lid closed only with power adapter and external screen |
| 2 | AI agents and apps that work | Agents IA et apps en activité | no |
| 3 | Sleep, even with a screen plugged in | En veille, même avec un écran branché | yes |
| 4 | Rules | Règles | yes |
| 5 | Delayed hibernation | Hibernation différée | no |
| 6 | Safety guards | Protections | heat and longest time only; no screen lock |
| 7 | Know what happened | Savoir ce qui s'est passé | yes |
| 8 | At your fingertips | À portée de main | yes, without Hibernate Now |
| 9 | Private and open | Privé et open source | private only |

The long text of each feature is the website's (ChanOJ/SleepSteward-site, `src/strings/`, keys `features.*`). In the
AI agents one, drop "only Claude Code has been tested so far" (decided 2026-12-01): public texts
list the supported agents without a testing caveat.

## 7. Keywords (website, GitHub topics, directories)

stay awake, keep awake, prevent sleep, sleep, lid, clamshell mode, external display,
hibernation, battery, AI agents, menu bar, power management

**Search terms** (Google suggestions, 2026-12-10). Use these words in headings, questions and
answers where they read naturally; never stack them.

- Keep awake: "keep Mac awake", "prevent Mac from sleeping", "keep Mac awake when lid closed",
  "caffeinate".
- Lid: "MacBook lid closed external monitor", "MacBook not sleeping lid closed", "MacBook sleep
  when lid closed", "clamshell mode".
- Battery: "MacBook battery drain while sleeping", "MacBook hibernate".
- AI agents: "keep Mac awake for Claude Code".
- Say "external monitor" alongside "external display" or "screen": it is the most searched word.
- Pair the name with "Mac" in links and listings: "Sleep Steward" alone finds sleep-tracking apps.

## 7b. Guides (website pages, one search question each)

Four pages answer one question each (added 2026-12-10), in every language of the site, with
English addresses (`/fr/hibernation/`). Each page: the question as people type it (h1), the
direct answer in its first sentence, why macOS does it (facts from `macos-behavior.md` only), how
to do it without an app (the real `pmset` or `caffeinate` command and its limits), how Sleep
Steward does it (the exact setting), three short questions. The home page links to them from its
footer ("Guides") and from the matching FAQ answer.

Voice: the "without an app" part is honest and complete, as it earns the reader's trust; no
claim that the commands are dangerous or broken beyond their limits as seen.

| Address | Tab title | h1 | Direct answer |
|---|---|---|---|
| `sleep-with-external-monitor/` | Make your MacBook sleep when the lid closes, with an external monitor | Why doesn't my MacBook sleep when I close the lid with an external monitor? | On the power adapter with an external monitor, macOS keeps a MacBook awake after the lid closes (clamshell mode), and System Settings has no option to turn this off. |
| `hibernation/` | Stop your MacBook battery draining while it sleeps | Why does my MacBook battery drain while sleeping? | A sleeping Mac keeps its memory powered and wakes now and then; hibernation saves the memory to disk and stops drawing power. |
| `lid-closed/` | Keep your Mac awake with the lid closed | How do I keep my MacBook awake with the lid closed? | With the power adapter and an external monitor, macOS already does; on battery or without a screen, it needs `pmset disablesleep` or an app. |
| `ai-agents/` | Keep your Mac awake while Claude Code, Codex or Cursor works | How do I keep my Mac awake while an AI agent works? | Run the agent under `caffeinate -i`, or let a hook keep the Mac awake only while the agent works. |

Local search terms for the translations: French "capot fermé", "écran externe"; German
"zugeklappt", "externer Monitor"; Japanese "クラムシェル"; Chinese "合盖", "外接显示器".
The full texts are the website's (ChanOJ/SleepSteward-site, `src/strings/`, keys `guide.*`).

## 8. ClamStop Lite (Mac App Store)

Derived from the above by removing what Lite does not have: AI agents, watched apps and commands,
hibernation, staying awake with the lid closed on battery or without a screen, screen lock,
battery guard. App Review rules: no mention of the full edition, donations, source code or other
platforms; no Apple trademark in the keywords.

### Subtitle (30 characters)

- EN: `Fine-tune how your Mac sleeps`
- FR: `Réglez la veille de votre Mac`

### Promotional text (170 characters)

- EN: `Choose what your MacBook does when you close the lid or plug in an external screen.`
- FR: `Choisissez ce que fait votre MacBook quand vous fermez le capot ou branchez un écran externe.`

### Description (4000 characters)

```text
Keep your Mac awake from the menu bar, for a set time or until a time of day.

When you are done, closing the lid can put it to sleep, even with an external display plugged in. Rules can decide otherwise, according to the power adapter, the screen and the time.

STAY AWAKE WHEN YOU NEED IT
• From the menu bar: for a few minutes, a few hours, until a time or until you turn it off
• Let the screens sleep or keep them on
• With the lid closed, your Mac stays awake only with the power adapter and an external screen plugged in

SLEEP WHEN YOU CLOSE THE LID
• Even with a screen, keyboard and power adapter plugged in
• Different choices on power adapter and on battery

RULES
• According to an external screen, the power source, the time and the day of the week

SAFETY GUARDS
• Sleep when the Mac gets very hot
• A time limit for staying awake

UNDERSTAND WHAT HAPPENS
• What keeps my Mac awake, and since when
• A sleep journal: lid, sleep, wake and battery used
• An optional report after a long sleep

PRIVATE
No account, no tracking, no data collected, no network connection.

ClamStop Lite works while it runs: turn on "Open at login" to keep it ready. Requires macOS 14 or later.
```

```text
Gardez votre Mac allumé depuis la barre des menus, pour une durée choisie ou jusqu'à une heure précise.

Quand vous avez terminé, fermer le capot peut le mettre en veille, même avec un écran externe branché. Des règles peuvent en décider autrement, selon l'adaptateur secteur, l'écran et l'heure.

ALLUMÉ QUAND VOUS EN AVEZ BESOIN
• Depuis la barre des menus : quelques minutes, quelques heures, jusqu'à une heure précise ou jusqu'à nouvel ordre
• Écrans laissés en veille ou gardés allumés
• Capot fermé, votre Mac ne reste allumé qu'avec l'adaptateur secteur et un écran externe branchés

MISE EN VEILLE À LA FERMETURE DU CAPOT
• Même avec un écran, un clavier et l'adaptateur secteur branchés
• Des choix différents sur secteur et sur batterie

RÈGLES
• Selon l'écran externe, l'alimentation, l'heure et le jour de la semaine

PROTECTIONS
• Mise en veille quand le Mac chauffe beaucoup
• Une durée maximale d'éveil

POUR COMPRENDRE CE QUI SE PASSE
• Ce qui maintient votre Mac allumé, et depuis quand
• Un journal de veille : capot, veille, réveil et batterie consommée
• Un rapport facultatif après une longue veille

VIE PRIVÉE
Aucun compte, aucun pistage, aucune donnée collectée, aucune connexion au réseau.

ClamStop Lite agit tant qu'il est ouvert : activez "Ouvrir avec la session" pour l'avoir toujours prêt. Nécessite macOS 14 ou version ultérieure.
```

### Keywords (100 bytes; the name and subtitle are indexed already)

- EN: `stay,prevent,awake,lid,closed,clamshell,display,monitor,screen,timer,battery,menu bar,dock,rules`
- FR: `capot,fermé,clamshell,écran,moniteur,minuteur,batterie,barre des menus,dock,règles,éveil,allumé`

## 9. The lid explanation (help and "Why" texts only)

For the in-app ⓘ help next to the lid setting and the website FAQ, never as the introduction:

> When a MacBook is connected to power and to an external display, macOS keeps it awake after the
> lid closes (clamshell mode). System Settings has no option to turn this off.

## 10. Where each block goes

| Surface | Blocks |
|---|---|
| Website | tab title (1), slogan and headlines (2), lead (3), two lines (meta), summary in place of "Why Sleep Steward?" (5), feature order (6), social images (slogan), guides (7b) |
| App | lead in About (already done), lid explanation in the ⓘ help (9) |
| README | lead (3), short summary (5b), a short FAQ taken from the website's; no longer identical to the ⓘ help. `README.<lang>.md`: the same blocks in that language, the website's FAQ translations |
| GitHub | two lines (description), keywords and search terms (topics, 20 at most) |
| Homebrew tap | one line (cask `desc`), two lines (tap README) |
| mach73.eu | page title (tab title (1) with "free Mac app"), card heading "Sleep Steward" then the slogan and rotating headlines (2), short summary with its offer paragraph (5b, owner's choice of 2026-12-12: half as long), features (card); two lines (meta description, structured data) |
| Mac App Store | section 8 |
| Directories, awesome lists | one line, two lines, keywords |
