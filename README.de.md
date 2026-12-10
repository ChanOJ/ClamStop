<p align="center">
  <img src="https://sleepsteward.mach73.eu/img/icon-256.png" width="128" height="128" alt="">
</p>

<h1 align="center">Sleep Steward</h1>

<!-- Translation of README.md: keep it in step with it. Lead: the app's About tagline; summary: docs/brand.md (section 5b). -->
<p align="center">
  <a href="README.md">English</a> |
  <a href="README.de.md">Deutsch</a> |
  <a href="README.es.md">Español</a> |
  <a href="README.fr.md">Français</a> |
  <a href="README.ja.md">日本語</a> |
  <a href="README.zh-Hans.md">简体中文</a>
</p>

Lege genau fest, wie dein MacBook in den Ruhezustand wechselt, wenn du den Deckel schließt, einen
externen Bildschirm anschließt oder lange Aufgaben laufen lässt.

Dein Mac bleibt wach, solange KI-Agenten, Apps oder Befehle arbeiten, oder so lange du willst, und
kann danach in den Ruhezustand wechseln. Beim Zuklappen kann er in den Ruhezustand gehen, auch mit
externem Bildschirm, und ein Mac im Ruhezustand kann in den Tiefschlaf wechseln, um die Batterie
zu schonen. Regeln und Schutzfunktionen (Wärme, Netzteil, Batterie) erledigen den Rest.

Eine App für das, wofür es sonst mehrere braucht. Kostenlos, mit allen Funktionen, und das bleibt
so.

Voraussetzung: macOS 14 Sonoma oder neuer (Apple Chip oder Intel).

Website: <https://sleepsteward.mach73.eu/de/>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://sleepsteward.mach73.eu/img/menu-settings-de-dark.png">
  <img src="https://sleepsteward.mach73.eu/img/menu-settings-de-light.png" width="440"
       alt="Das Menü von Sleep Steward unter der Menüleiste, dann sein Einstellungsfenster. Das Menü zeigt, was den Mac wach hält, etwa Claude Code, dann &quot;Wach bleiben&quot;, &quot;Jetzt in den Ruhezustand&quot; und &quot;Jetzt in den Tiefschlaf&quot;. Die Einstellungen, Tab &quot;Allgemein&quot;: Beim Zuklappen geht der Mac in den Ruhezustand, auch mit angeschlossenem Bildschirm, und nach 1 Stunde in den Tiefschlaf.">
</picture>
</p>

<p align="center">
  <a href="#installation">Installation</a> · <a href="docs/user-guide.md">Benutzerhandbuch (Englisch)</a> ·
  <a href="#fragen-und-antworten">Fragen und Antworten</a> ·
  <a href="#über-funktionen-abstimmen">Über Funktionen abstimmen</a> ·
  <a href="#lizenz">Lizenz</a>
</p>

## Installation

> **Offizielle Downloads**: nur die [Versionen dieses Repositorys](https://github.com/ChanOJ/SleepSteward/releases)
> und der [Sleep-Steward-Tap](https://github.com/ChanOJ/homebrew-tap) für Homebrew. Beide sind
> signiert und notarisiert.

### Homebrew

Homebrew lädt einen Cask aus einem fremden Tap erst, wenn du ihm vertraust:

```bash
brew trust --cask chanoj/tap/sleep-steward
```

```bash
brew install --cask chanoj/tap/sleep-steward
```

### Herunterladen

1. Lade `SleepSteward-<version>.dmg` von der
   [neuesten Version](https://github.com/ChanOJ/SleepSteward/releases/latest) herunter.
2. Optional: Lade die `.sha256`-Datei daneben herunter und prüfe den Download:

   ```bash
   cd ~/Downloads && shasum -a 256 -c SleepSteward-*.dmg.sha256
   ```

3. Öffne das DMG und ziehe **Sleep Steward** auf **Applications**. Wirf das DMG aus.

Wenn du es selbst bauen willst, siehe [Build from source](docs/building.md) (Englisch).

### Erster Start

1. Öffne Sleep Steward aus dem Ordner "Programme". Die Versionen sind signiert und notarisiert,
   daher öffnet macOS sie ganz normal; für einen eigenen Build siehe
   [Opening an unsigned build](docs/building.md#opening-an-unsigned-build) (Englisch).
2. [Erlaube den Hintergrunddienst](#hintergrunddienst-erlauben).
3. Aktiviere **Bei der Anmeldung öffnen** (Tab **App**): Sleep Steward funktioniert nur, solange die
   App läuft.

### Hintergrunddienst erlauben

Den Mac in den Tiefschlaf zu versetzen, erfordert Administratorrechte. Deshalb installiert Sleep
Steward einen kleinen Hintergrunddienst; macOS bittet dich, ihn zu genehmigen.

1. Beim ersten Start registriert Sleep Steward den Dienst. Das Einstellungsfenster zeigt
   "Wartet auf Zustimmung in den Systemeinstellungen".
2. Klicke auf **Systemeinstellungen öffnen …** oder öffne **Systemeinstellungen > Allgemein >
   Anmeldeobjekte & Erweiterungen** (**Anmeldeobjekte** unter macOS 14).
3. Aktiviere unter **App-Hintergrundaktivitäten** (**Im Hintergrund erlauben** unter älteren
   macOS-Versionen) den Schalter bei **Sleep Steward**, sodass er blau wird, und authentifiziere
   dich mit Administratorrechten:

   <picture>
     <source media="(prefers-color-scheme: dark)" srcset="docs/images/allow-background-service-dark.png">
     <img src="docs/images/allow-background-service-light.png" width="444"
          alt="Der Schalter von Sleep Steward, der in den Systemeinstellungen zu aktivieren ist">
   </picture>

4. macOS kann Sleep Steward in diesem Moment beenden: Öffne es erneut aus dem Ordner "Programme".
   Der Status aktualisiert sich dann innerhalb weniger Sekunden.

## Funktionen

- **Deckel und Tiefschlaf**: Ruhezustand beim Zuklappen, auch mit externem Bildschirm, danach
  Tiefschlaf nach einer Verzögerung, mit eigenen Einstellungen für den Batteriebetrieb.
- **Wach bleiben**: über die Menüleiste, für eine bestimmte Zeit, bis zu einer Uhrzeit oder bis du
  es beendest.
- **KI-Agenten**: wach bleiben, solange Claude Code, Codex, Gemini CLI, Cursor und andere Agenten
  arbeiten, über ihre Hooks.
- **Aktive Apps**: wach bleiben, solange ausgewählte Apps oder Befehle arbeiten.
- **Regeln**: Entscheidung nach Netzteil, Bildschirm und Uhrzeit.
- **Schutzfunktionen**: Wärme, Netzteil, Dauer und Batterie werden überwacht, solange der Deckel
  geschlossen ist.
- **Diagnose**: ein Ruheprotokoll, ein Ruhezustandsbericht, was den Mac wach hält, eine
  Systemprüfung.

Jede Einstellung ist im [Benutzerhandbuch](docs/user-guide.md) (Englisch) beschrieben, ebenso die
[Befehlszeile](docs/user-guide.md#command-line) und die
[Deinstallation](docs/user-guide.md#uninstall). Aufbau des Codes:
[docs/architecture.md](docs/architecture.md); zum Mitwirken siehe
[CONTRIBUTING.md](CONTRIBUTING.md) (Englisch).

## Fragen und Antworten

### Warum geht mein MacBook mit externem Monitor beim Zuklappen nicht in den Ruhezustand?

Ist ein MacBook mit dem Netzteil und einem externen Bildschirm verbunden, hält macOS es nach dem
Zuklappen wach (Clamshell-Modus). In den Systemeinstellungen gibt es keine Option, um das
abzuschalten. Mit Sleep Steward kann der Mac beim Zuklappen sofort in den Ruhezustand gehen.

### Wie halte ich meinen Mac bei geschlossenem Deckel wach?

Wähle im Sleep-Steward-Menü **Wach bleiben** für die gewünschte Dauer, lege eine Regel für deinen
Schreibtisch an oder stelle **Beim Schließen des Deckels** auf **Wie macOS**. Schutzfunktionen
beenden das Wachbleiben, wenn der Mac sehr heiß wird oder der Batteriestand niedrig ist.

### Warum entlädt sich die Batterie meines MacBook im Ruhezustand?

Ein Mac im Ruhezustand hält seinen Arbeitsspeicher mit Strom versorgt und wacht ab und zu für das
Netzwerk und die Wartung auf: So ist die Batterie nach einigen Tagen leer. Im Tiefschlaf wird der
Arbeitsspeicher auf den Datenträger gesichert, und der Mac verbraucht keinen Strom mehr. Auf einem
Mac mit Apple Chip wirken die Standby-Verzögerungen von `pmset` nicht. Deshalb versetzt Sleep
Steward den Mac selbst in den Tiefschlaf: nach der gewählten Verzögerung von 5 Minuten bis
4 Stunden im Ruhezustand oder sofort bei niedrigem Batteriestand.

### Wie halte ich meinen Mac wach, solange Claude Code, Codex oder Cursor arbeitet?

Aktiviere in den Einstellungen **Wach bleiben, solange KI-Agenten arbeiten**. Sleep Steward fügt
den Agenten Hooks hinzu und hält den Mac wach, solange einer von ihnen arbeitet, auch bei
geschlossenem Deckel, und lässt ihn danach in den Ruhezustand wechseln. Hooks gibt es für Claude
Code, Codex, Gemini CLI, Antigravity, Cursor, GitHub Copilot CLI, Mistral Vibe und Kiro CLI.

### Kann ich stattdessen `caffeinate` oder `pmset` verwenden?

Ja, beide gehören zu macOS: `caffeinate` hält den Mac wach, solange ein Befehl läuft, und `pmset`
ändert die Ruhezustandseinstellungen des ganzen Systems. Sleep Steward erledigt das über die
Menüleiste, hört von selbst auf, wenn die Arbeit fertig ist, kümmert sich um Deckel und Tiefschlaf
und stellt beim Deinstallieren die Einstellungen wieder her, die es geändert hat.

### Funktioniert es auf MacBook Air, MacBook Pro und Desktop-Macs?

Ja, auf jedem Mac mit Apple Chip oder Intel-Prozessor und macOS 14 Sonoma oder neuer. Ein Mac
mini, iMac, Mac Studio oder Mac Pro hat keinen Deckel: Das Wachbleiben funktioniert genauso, und
ein Mac im Ruhezustand wechselt nach der gewählten Verzögerung in den Tiefschlaf.

Weitere Antworten in den [FAQ der Website](https://sleepsteward.mach73.eu/de/#faq).

## Über Funktionen abstimmen

Entscheide mit, was als Nächstes kommt: Stimme unter
[Ideas](https://github.com/ChanOJ/SleepSteward/discussions/categories/ideas?discussions_q=is%3Aopen+sort%3Atop)
mit dem Pfeil neben jedem Eintrag für die Funktionen ab, die du nutzen würdest (ein GitHub-Account
ist nötig). Fehlt etwas? Schlage dort eine neue Idee vor, auf Englisch. Probleme und Fehler gehören
in die [Issues](https://github.com/ChanOJ/SleepSteward/issues) (auf Englisch), Sicherheitsprobleme
in eine private Meldung ([SECURITY.md](SECURITY.md)). Die App verweist auf dieselbe Seite:
**Info > Über Funktionen abstimmen**.

## Lizenz

MIT, siehe [LICENSE](LICENSE).

Die Funktion, die den Mac für KI-Agenten wach hält, übernimmt Ideen und Regeln von
[clamshut](https://github.com/IshaanChamoli/clamshut) von Ishaan Chamoli (MIT), und die
Aktualisierungen nutzen [Sparkle](https://sparkle-project.org) (MIT): siehe
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
