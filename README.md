# MouseFix

Von **MrSpock222** – ein Nachbau von **[Mac Mouse Fix](https://github.com/noah-nuebling/mac-mouse-fix)** von Noah Nuebling:
gleiche Oberfläche, gleiche Funktionen, in Swift neu geschrieben.
Die App macht eine normale Maus mit Trackpad-Gesten, weichem Scrollen und frei belegbaren Tasten so gut wie ein Apple-Trackpad.

<p align="center">
  <img src="docs/buttons.png" width="420" alt="Tab Tasten">
  <img src="docs/scrolling.png" width="300" alt="Tab Scrollen">
</p>

> **Herkunft & Lizenz:** Dieses Projekt ist von Mac Mouse Fix abgeleitet. Die Oberfläche, die Standardbelegungen, Texte
> und vor allem das Wissen über die undokumentierten macOS-Schnittstellen (Gesten-Events, Symbolic Hot Keys …)
> stammen aus dem MMF-Quellcode, der unter der [MMF License](https://github.com/noah-nuebling/mac-mouse-fix/blob/master/License) steht.
> Für die private Nutzung gibt es keine Einschränkungen. **Wer eine daraus gebaute App veröffentlicht**, muss laut Lizenz
> sichtbar machen, dass sie von Mac Mouse Fix abgeleitet ist, und darf kein Geld dafür verlangen
> (es sei denn, sie ist eine wesentliche Weiterentwicklung). Wenn dir die App gefällt, unterstütze das Original.

## Funktionen

**Tasten** (Tab „Tasten“)
- Jede Maustaste belegen mit: *Klick*, *Doppelklick*, *Dreifachklick*, *Halten*, *Klicken und Ziehen*, *Klicken und Scrollen*, jeweils optional mit ⌃⌥⇧⌘
- Neue Taste hinzufügen: Mauszeiger ins „+“-Feld bewegen und die Taste klicken, doppelklicken, halten, ziehen …
- Aktionen: Nachschlagen & Übersicht, Intelligenter Zoom, Mittelklick, Zurück/Vorwärts (app-spezifisch wie im Original),
  Mission Control, Programmfenster, Schreibtisch, Launchpad, Spaces links/rechts, beliebige Tastenkürzel,
  Apple-exklusive Tasten (Spotlight, Siri, Mitteilungszentrale, Nicht stören, Helligkeit, Medien, Lautstärke)
- Ziehen: **Spaces & Mission Control** (3-Finger-Wischen) und **Scrollen & Navigieren** (2-Finger-Wischen mit Trägheit)
- Scrollen mit gehaltener Taste: Schreibtisch & Launchpad, Spaces wechseln, Zoomen, Horizontal, Drehen, Schnell, Präzise
- Standardbelegungen für Mäuse mit 3 bzw. 5+ Tasten, Option „Mauszeiger beim Ziehen fixieren“ (für Trackballs)

**Scrollen** (Tab „Scrollen“)
- Weichheit Aus / Normal / Hoch, Trackpad-Simulation (Swipe-Navigation in Safari, Gummiband-Effekt, Trägheit)
- Geschwindigkeit macOS / Niedrig / Mittel / Hoch mit Beschleunigung, „Präzises Scrollen“ bei langsamer Bewegung
- Richtung umkehren (unabhängig vom Trackpad)
- Sondertasten: ⌥ präzise, ⇧ horizontal, ⌘ zoomen, ⌃ schnell (frei änderbar)

**Allgemein**
- MouseFix aktivieren: läuft im Hintergrund weiter, wenn das Fenster geschlossen bzw. mit ⌘Q beendet wird, und startet bei der Anmeldung
- Menüleisten-Symbol zum schnellen Ein-/Ausschalten von Tasten und Scrollen
- Oberfläche auf Englisch und Deutsch (folgt der Systemsprache)

## Abgefangene Tasten

Sobald einer Maustaste im Tab „Tasten“ eine Aktion zugewiesen ist, wird sie von MouseFix *abgefangen*:
Andere Apps sehen diese Taste dann nicht mehr, nur noch die Aktion, die du ihr gegeben hast.
Nicht belegte Klicks (z. B. ein Einfachklick, wenn nur „Klicken und ziehen“ belegt ist) werden als normaler Klick weitergereicht.
Willst du eine Taste wieder in einer anderen App (z. B. einem Spiel oder einem Maus-Treiber) nutzen, lösche ihre Zeilen in der Tabelle
oder schalte „Tasten“ über das Menüleisten-Symbol kurz aus. Dasselbe gilt fürs Scrollen.

## Download

Die fertige App gibt es unter [**Releases**](https://github.com/MrSpock222/MouseFix/releases/latest) (macOS 13 oder neuer):

1. `MouseFix-x.y.z.zip` herunterladen, entpacken und `MouseFix.app` in den Ordner **Programme** ziehen.
2. Die App ist nicht von Apple notarisiert. Beim ersten Öffnen blockiert macOS sie deshalb. Gehe dann zu
   **Systemeinstellungen → Datenschutz & Sicherheit** und klicke unten auf **„Trotzdem öffnen“**.
   Alternativ im Terminal: `xattr -dr com.apple.quarantine /Applications/MouseFix.app`
3. MouseFix öffnen und unter **Datenschutz & Sicherheit → Bedienungshilfen** erlauben.

## Bauen & Installieren

Es braucht nur die Xcode Command Line Tools (`xcode-select --install`), kein Xcode.

```bash
./build.sh            # baut build/MouseFix.app
./build.sh install    # baut und kopiert nach /Applications
```

Beim ersten Start fragt die App nach Zugriff auf die **Bedienungshilfen**
(Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen). Ohne diesen Zugriff kann keine Maus-App Eingaben verändern.

> **Wichtig nach jedem Neubau:** Die App ist nur ad-hoc signiert. Nach einem neuen Build erkennt macOS sie
> deshalb nicht mehr als dieselbe App. Entferne dann den alten Eintrag in den Bedienungshilfen mit „–“ und füge sie neu hinzu,
> oder setze die Berechtigung zurück: `tccutil reset Accessibility local.mousefix.app`

Der Login-Eintrag wird nur angelegt, wenn die App in `/Applications` (oder `~/Applications`) liegt.

**Updates:** Ist „Nach Updates suchen“ aktiviert, schaut die App beim Öffnen des Fensters in die
[Releases dieses Repos](https://github.com/MrSpock222/MouseFix/releases) und meldet neuere Versionen
(mit „Beta-Versionen erhalten“ auch Pre-Releases). Die Versionsnummer steht in `build.sh` (`VERSION=`), Release-Tags heißen z. B. `v1.1.0`.

## Entwicklung

```bash
swift build                              # Debug-Build
.build/debug/MouseFix --selftest         # prüft die Klick-Erkennung, ohne echte Events zu senden
MOUSEFIX_SKIP_AX_SHEET=1 build/MouseFix.app/Contents/MacOS/MouseFix   # UI ohne Bedienungshilfen-Dialog ansehen
```

```
Sources/
  CMouseFixPrivate/        C-Schicht für private APIs (per dlsym, nichts Privates wird gelinkt)
  MouseFix/
    Config/                Datenmodell (Trigger, Effekte, Einstellungen) + JSON-Speicherung
    Engine/                Event-Tap auf eigenem Thread
      ButtonHandler        Klickzyklen: Klick / Doppel / Dreifach / Halten / Ziehen / Scrollen
      DragHandler          Dock-Swipes und 2-Finger-Swipes inkl. Trägheit
      ScrollHandler        Weiches Scrollen, Beschleunigung, Modifikationen
      Output/              Systemaktionen, Tastatur, Trackpad-Gesten-Simulation
    UI/                    SwiftUI-Tabs (Allgemein, Tasten, Scrollen, Über)
    App/                   AppDelegate, Fenster, Menüleiste, Selbsttest
Resources/de.lproj/        Deutsche Übersetzung
Scripts/make_icon.swift    Erzeugt das App-Icon
```

Die Einstellungen liegen in `~/Library/Application Support/local.mousefix.app/config.json`.

## Unterschiede zum Original

Nicht übernommen wurden: Lizenz-, Testzeitraum- und Bezahlsystem, automatische Installation von Updates (Sparkle; es gibt nur einen Hinweis auf neue Releases),
Kombinationen aus mehreren Maustasten (z. B. „Taste 4 klicken + Taste 5 klicken“), der App-Umschalter
und weitere Sprachen außer Englisch und Deutsch. Original und Nachbau sind zwei getrennte Apps:
Das Original nutzt einen separaten Helfer-Prozess, MouseFix ist eine einzige App, die nach dem Schließen
des Fensters im Hintergrund weiterläuft.

Die Gesten-Simulation stützt sich auf undokumentierte macOS-Schnittstellen. Unter macOS 27 werden Dock-Swipes
(Spaces, Mission Control, Launchpad) als angehängtes IOHIDEvent gesendet, unter älteren Versionen über CGEvent-Felder,
wie im Original.

## Lizenz

MouseFix ist von Mac Mouse Fix abgeleitet und steht deshalb ebenfalls unter der [MMF License](License).
Danke an Noah Nuebling für Mac Mouse Fix und die jahrelange Reverse-Engineering-Arbeit, auf der dieses Projekt aufbaut.
