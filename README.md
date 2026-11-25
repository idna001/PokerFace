# ScheinAus

**Ein Mac, der nur so tut, als wäre er aus.**

ScheinAus ist eine kleine Menüleisten-App für macOS. Auf Knopfdruck tut sie so, als würde der Mac heruntergefahren: Der Bildschirm wird schwarz, und der Mac geht in den Ruhezustand. Beim nächsten Aufwecken spielt sie einen Neustart vor, mit Apple-Logo, Ladebalken und danach dem Anmeldebildschirm. In Wirklichkeit lief der Mac im Ruhezustand weiter, und nach der Anmeldung sind alle Programme und Fenster noch genau so offen wie vorher.

Der Modus gilt immer **nur für ein einziges Aufwecken**. Danach verhält sich der Mac wieder ganz normal.

<p align="center">
  <img src="docs/screenshots/startbildschirm.png" alt="Vorgetäuschter Startbildschirm mit Apple-Logo und Ladebalken" width="640">
</p>

> **Status: Testphase.** Das Projekt ist noch nicht auf vielen Geräten erprobt. Siehe [Bekannte Grenzen](#bekannte-grenzen) und [Testen](#testen).

---

## Inhalt

- [Wie es abläuft](#wie-es-abläuft)
- [Voraussetzungen](#voraussetzungen)
- [Installation](#installation)
- [Bedienung](#bedienung)
- [Abbrechen](#abbrechen)
- [Steuerung per Kurzbefehl oder URL](#steuerung-per-kurzbefehl-oder-url)
- [Einstellungen anpassen](#einstellungen-anpassen)
- [Testen](#testen)
- [Bekannte Grenzen](#bekannte-grenzen)
- [Fehlerbehebung](#fehlerbehebung)
- [Wie es technisch funktioniert](#wie-es-technisch-funktioniert)
- [Sicherheit und Datenschutz](#sicherheit-und-datenschutz)
- [Projektstruktur](#projektstruktur)
- [Mitmachen](#mitmachen)
- [Lizenz und Marken](#lizenz-und-marken)

---

## Wie es abläuft

```
 „Ausschalten vortäuschen“
          │
          ▼
 Bildschirm blendet auf Schwarz, Ton stumm, Dock/Menüleiste/Cursor weg
          │   (nach ca. 4 s oder Deckel zu)
          ▼
 Mac geht in den Ruhezustand  ── sieht aus wie „aus“
          │
          │   Aufwecken: Deckel auf, Taste oder Power-Knopf
          ▼
 Schwarz (≈ 1,8 s) → Apple-Logo + Ladebalken (≈ 13 s, stockt realistisch)
          │
          ▼
 Schwarz (≈ 1 s) → echter macOS-Sperrbildschirm wird eingeblendet
          │
          ▼
 Modus ist wieder aus. Nach der Anmeldung ist alles wie vorher.
```

## Voraussetzungen

| | |
|---|---|
| macOS | 13 Ventura oder neuer (entwickelt unter macOS 26) |
| Prozessor | Apple Silicon (M1 und neuer). Intel wird derzeit nicht gebaut, siehe [Mitmachen](#mitmachen). |
| Zum Bauen | Xcode oder die Command Line Tools (`xcode-select --install`) |
| Konto | Ein Benutzerkonto mit Passwort, sonst gibt es keinen Sperrbildschirm |

## Installation

### Aus dem Quellcode bauen

```bash
git clone https://github.com/idna001/ScheinAus.git
```

```bash
cd ScheinAus && ./build.sh
```

```bash
ditto ScheinAus.app /Applications/ScheinAus.app
```

```bash
open /Applications/ScheinAus.app
```

`build.sh` kompiliert `main.swift` mit `swiftc`, legt das App-Bundle samt `Info.plist` an und signiert es ad hoc (`codesign --sign -`). Ein Xcode-Projekt ist nicht nötig.

### Beim Anmelden automatisch starten

**Systemeinstellungen → Allgemein → Anmeldeobjekte → „+“** und `ScheinAus.app` auswählen.

### Auf weitere Macs übertragen

`ScheinAus.app` einfach auf den anderen Mac kopieren und nach `/Applications` legen. Wird die App über AirDrop, Mail oder einen Download übertragen, setzt macOS eine Quarantäne-Markierung. Dann beim ersten Start mit Rechtsklick → **Öffnen** bestätigen.

## Bedienung

Nach dem Start erscheint ein Mond-Symbol (☾ zZ) in der Menüleiste:

| Menüpunkt | Wirkung |
|---|---|
| **Ausschalten vortäuschen** | Startet den Ablauf oben. Gilt für genau ein Aufwecken. |
| **Test: Startanimation über Sperrbildschirm** | Sperrt den Mac sofort und spielt die Startanimation ab, ohne Ruhezustand. Gut zum Ausprobieren. |
| **ScheinAus beenden** | Beendet die App. |

Beim ersten Stummschalten fragt macOS eventuell, ob ScheinAus Apple-Ereignisse senden darf. Das wird nur für die Lautstärke gebraucht.

## Abbrechen

| Wann | Wie | Ergebnis |
|---|---|---|
| Bildschirm ist schwarz, Mac schläft noch nicht | **Control + Option** zusammen **3 Sekunden** halten | Zurück zum normalen Schreibtisch |
| Während der Startanimation | **Zweimal Escape** schnell hintereinander (innerhalb von 0,7 s) | Sofort zum Sperrbildschirm |
| Während der Startanimation (Ersatzweg) | **Doppelklick in die linke obere Ecke** (150 × 150 pt). Der Cursor ist unsichtbar, also den Finger weit nach links oben schieben. | Sofort zum Sperrbildschirm |

> **Hinweis zu Escape:** Ist der Mac beim Aufwachen schon gesperrt, gehört die Tastatur dem Passwortfeld des Sperrbildschirms. macOS reicht Tastendrücke dann aus Sicherheitsgründen nicht an andere Apps weiter (*Secure Input*). In diesem Fall funktioniert nur der Doppelklick in die Ecke. Mausklicks landen immer beim obersten Fenster, und das ist die Animation.

## Steuerung per Kurzbefehl oder URL

ScheinAus registriert das URL-Schema `scheinaus://`:

| URL | Wirkung |
|---|---|
| `scheinaus://aktivieren` | wie „Ausschalten vortäuschen“ |
| `scheinaus://test` | wie „Test: Startanimation …“ |

**Kurzbefehle-App:** Neuen Kurzbefehl anlegen, Aktion **„URL öffnen“** mit `scheinaus://aktivieren` hinzufügen. Tipp: Vorher die Aktion **„Fokus festlegen“** einbauen, dann erscheinen keine Mitteilungen auf dem Sperrbildschirm. Nach einem echten Neustart gäbe es dort keine.

**Terminal:**

```bash
open "scheinaus://aktivieren"
```

## Einstellungen anpassen

Alle Zeiten und Größen stehen ganz oben in [`main.swift`](main.swift) im Block `enum Config`. Nach einer Änderung neu bauen und die App in `/Applications` ersetzen.

| Wert | Standard | Bedeutung |
|---|---|---|
| `fadeToBlack` | 1,2 s | Dauer des Ausblendens auf Schwarz |
| `sleepDelay` | 2,5 s | Wartezeit auf Schwarz, bevor der Mac von selbst schläft |
| `blackBeforeLogo` | 1,8 s | Schwarz nach dem Aufwecken, bevor das Logo erscheint |
| `progressKeyframes` | 12,6 s | Verlauf des Ladebalkens als (Zeit, Fortschritt)-Paare. Zwischen den Punkten wird weich interpoliert. |
| `barAppearsAt` | 0,6 s | Ab wann der Balken unter dem Logo sichtbar ist |
| `holdAfterFull` | 0,7 s | Wie lange der volle Balken stehen bleibt |
| `blackBeforeLogin` | 1,1 s | Schwarz zwischen Logo und Anmeldebildschirm |
| `revealFade` | 0,9 s | Einblenden des Sperrbildschirms |
| `secretHold` | 3 s | Haltedauer für Control + Option |
| `doubleEscapeWindow` | 0,7 s | Maximaler Abstand der beiden Escape-Drücke |
| `cornerSize` | 150 pt | Größe der Ecke für den Doppelklick-Abbruch |

### Vorschau ohne Sperren

Das Aussehen des Startbildschirms lässt sich als PNG erzeugen, ohne dass irgendetwas gesperrt wird:

```bash
./ScheinAus.app/Contents/MacOS/ScheinAus --render vorschau.png 1470 956 0.45
```

Die Argumente sind Breite, Höhe (in Punkten) und Fortschritt (0 bis 1).

## Testen

Weil die App den Bildschirm sperrt und in den Ruhezustand schickt, gibt es keine automatischen Tests. Bitte diese Liste von Hand durchgehen:

- [ ] **Test-Menüpunkt:** Logo und Ladebalken erscheinen *über* dem Sperrbildschirm, danach wird der Sperrbildschirm eingeblendet.
- [ ] **Voller Ablauf, Deckel:** Aktivieren, zuklappen, aufklappen. Die Startanimation erscheint, kein Schreibtisch blitzt auf.
- [ ] **Voller Ablauf, Taste/Power-Knopf:** Aktivieren, warten bis der Mac schläft, Taste drücken.
- [ ] **Abbruch vor dem Schlafen:** Control + Option 3 s halten, dann ist der Schreibtisch wieder da, und Dock, Menüleiste, Cursor und Ton sind zurück.
- [ ] **Zweimal Escape** während der Animation
- [ ] **Doppelklick links oben** während der Animation
- [ ] **Einmaligkeit:** Nach einem Durchlauf schläft und weckt der Mac wieder ganz normal.
- [ ] **Ton:** War der Ton vorher an, ist er danach wieder an. War er vorher stumm, bleibt er stumm.
- [ ] **Externer Monitor:** Alle Bildschirme sind abgedeckt.

Ergebnisse bitte mit Mac-Modell und macOS-Version als Issue festhalten.

## Bekannte Grenzen

Ein aufmerksamer Mensch kann den Unterschied zu einem echten Neustart bemerken:

| Unterschied | Echter Neustart | ScheinAus |
|---|---|---|
| Touch ID am Sperrbildschirm | Erst nach Passworteingabe verfügbar | Funktioniert sofort |
| Startton | Bei Apple Silicon normalerweise hörbar (falls nicht deaktiviert) | Kein Ton |
| Mitteilungen am Sperrbildschirm | Keine | Möglich, siehe Fokus-Tipp oben |
| Nach der Anmeldung | Programme geschlossen (außer „Fenster wieder öffnen“) | Alles noch offen |
| Power-Knopf 10 s halten | Mac startet | Erzwingt echtes Ausschalten, Ungespeichertes geht verloren |
| Tastaturbeleuchtung | aus beim Booten | Kann beim Aufwecken kurz angehen |
| Akku | 0 % Verbrauch | Ruhezustand verbraucht sehr wenig Strom |

Außerdem:

- **Animation über dem Sperrbildschirm:** Das Fenster liegt eine Ebene über `CGShieldingWindowLevel`. Unter macOS 26 sollte das funktionieren, Apple könnte es in künftigen Versionen aber unterbinden. Dann zeigt der *Test*-Menüpunkt direkt den Sperrbildschirm.
- **Sperren** nutzt die nicht offizielle Funktion `SACLockScreenImmediate` aus dem privaten `login.framework`, dieselbe, die hinter **Ctrl + Cmd + Q** steckt. Fehlt sie, wird nur protokolliert und nicht gesperrt.
- **Verwaltete Macs (MDM):** Firmenrichtlinien können Bildschirmsperre und Ruhezustand anders regeln. Das Verhalten kann dann abweichen.

## Fehlerbehebung

| Problem | Lösung |
|---|---|
| Bildschirm bleibt schwarz und nichts passiert | Control + Option 3 s halten. Spätestens das nächste Aufwecken beendet den Modus. Im Notfall Power-Knopf 10 s halten. |
| Statt der Animation sofort der Sperrbildschirm | macOS lässt kein Fenster über die Sperre. Bitte als Issue melden, mit macOS-Version. |
| Ton bleibt stumm | Lautstärke-Taste drücken oder Systemeinstellungen → Ton. Eventuell wurde die Berechtigung für Apple-Ereignisse abgelehnt: Systemeinstellungen → Datenschutz & Sicherheit → Automation. |
| „App ist beschädigt“ / lässt sich nicht öffnen | Quarantäne entfernen: `xattr -dr com.apple.quarantine /Applications/ScheinAus.app` |
| Mac schläft nach dem Aktivieren nicht ein | Etwas verhindert den Ruhezustand (z. B. Amphetamine, Präsentation, laufender Download). Einfach zuklappen. |
| Protokoll ansehen | `log stream --predicate 'process == "ScheinAus"'` |

## Wie es technisch funktioniert

Eine Datei, [`main.swift`](main.swift), AppKit, keine Abhängigkeiten.

1. **Abdeckfenster** (`CoverWindow`): randloses, schwarzes Fenster pro Bildschirm. Es liegt auf Ebene `CGShieldingWindowLevel() + 1`, also über dem Sperrbildschirm, ist auf allen Spaces sichtbar und hat `canBecomeVisibleWithoutLogin = true`. Der Cursor wird über ein leeres `NSCursor`-Bild und `NSCursor.hide()` versteckt.
2. **Kiosk-Modus**: `NSApp.presentationOptions` blendet Dock und Menüleiste aus und sperrt App-Wechsel, Sofort beenden, Abmelden und das Apple-Menü, solange das Fenster schwarz ist.
3. **Ton**: Über `NSAppleScript` wird `set volume output muted` gesetzt. Der vorherige Zustand wird gemerkt und am Ende wiederhergestellt.
4. **Ruhezustand**: `/usr/bin/pmset sleepnow`. Das braucht keine Administratorrechte.
5. **Aufwecken**: `NSWorkspace.didWakeNotification` startet die Startanimation, aber nur, wenn der Modus scharf geschaltet ist.
6. **Sperren**: `SACLockScreenImmediate()` wird per `dlopen`/`dlsym` geladen. So liegt der echte Sperrbildschirm sicher unter der Animation.
7. **Startanimation** (`BootView`): SF Symbol `applelogo`, weiß eingefärbt. Der Ladebalken wird mit 30 fps zwischen den Keyframes per Smoothstep interpoliert.
8. **Aufdecken**: Das Fenster wird ausgeblendet, darunter erscheint der echte Sperrbildschirm. Danach steht der Zustand wieder auf `idle`.

Zustände: `idle → armed → booting → idle` (bzw. `armed → idle` beim geheimen Abbruch). Details siehe [docs/ARCHITEKTUR.md](docs/ARCHITEKTUR.md).

## Sicherheit und Datenschutz

- ScheinAus **fragt kein Passwort ab und zeigt keinen nachgebauten Anmeldebildschirm.** Die Anmeldung erfolgt immer über den echten macOS-Sperrbildschirm.
- Es werden keine Daten gesammelt oder übertragen, und es gibt keinen Netzwerkzugriff.
- Die Tastatur-Überwachung ist nur aktiv, solange das Abdeckfenster zu sehen ist. Sie reagiert nur auf Control + Option bzw. Escape.
- Das Abdeckfenster ist **keine Sicherheitsgrenze**. Es ersetzt keine Bildschirmsperre. Geschützt wird der Mac durch den echten Sperrbildschirm darunter.

## Projektstruktur

```
.
├── main.swift            # die komplette App
├── build.sh              # baut und signiert ScheinAus.app
├── docs/
│   ├── ARCHITEKTUR.md    # Ablauf, Zustände, Designentscheidungen
│   └── screenshots/      # Bilder für dieses README
├── CHANGELOG.md
├── LICENSE
└── README.md
```

## Mitmachen

Ideen und offene Punkte:

- Universal-Build (Intel + Apple Silicon)
- Optionaler Startton
- Tastaturbeleuchtung beim Aufwecken unterdrücken
- Einstellungsfenster statt Konstanten im Code
- Darstellung an weitere Mac-Modelle angleichen (Logo-Größe, Balkenposition)
- Übersetzung von Oberfläche und Dokumentation ins Englische

Pull Requests und Issues sind willkommen. Bitte bei Änderungen am Aussehen Vorher/Nachher-Bilder beilegen (`--render` hilft dabei).

## Lizenz und Marken

Der Quellcode steht unter der [MIT-Lizenz](LICENSE).

Apple, das Apple-Logo und macOS sind Marken von Apple Inc. Dieses Projekt steht in keiner Verbindung zu Apple. Das Logo wird über das SF Symbol `applelogo` des Systems gezeichnet und ist **nicht** im Repository enthalten. Die SF-Symbols-Lizenz erlaubt Symbole mit Apple-Marken nur eingeschränkt. Vor einer öffentlichen Veröffentlichung sollte geprüft werden, ob das so in Ordnung ist, oder das Logo optional bzw. austauschbar gemacht werden.
