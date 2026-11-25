# Architektur

ScheinAus besteht aus einer einzigen Swift-Datei ([`main.swift`](../main.swift)) ohne Abhängigkeiten außer AppKit. Dieses Dokument beschreibt den Ablauf, die Zustände und warum bestimmte Entscheidungen so getroffen wurden.

## Bausteine

| Typ | Aufgabe |
|---|---|
| `Config` | Alle Zeiten, Größen und der Verlauf des Ladebalkens |
| `Audio` | Stummschalten und Wiederherstellen über `NSAppleScript` |
| `System` | Bildschirm sperren (`SACLockScreenImmediate`), Ruhezustand (`pmset sleepnow`) |
| `BootView` | Zeichnet Schwarz, Apple-Logo und Ladebalken. Versteckt den Cursor, erkennt den Doppelklick in der Ecke. |
| `CoverWindow` | Randloses Fenster pro Bildschirm über dem Sperrbildschirm |
| `AppDelegate` | Menüleiste, URL-Schema, Zustandsautomat, Ereignis-Monitore |

## Zustandsautomat

```
            activate()                       didWake
   idle ───────────────▶ armed ─────────────────────────▶ booting
    ▲                      │                                 │
    │   Ctrl+Opt 3 s       │                                 │ Animation fertig
    └──────────────────────┘                                 │ oder 2× Esc
    ▲                                                        │ oder Doppelklick Ecke
    └────────────────────────────────────────────────────────┘
                       leaveCover()

   testBoot(): idle ──▶ booting (ohne Ruhezustand)
```

- **idle**: Nichts aktiv. Der Mac verhält sich normal.
- **armed**: Abdeckfenster schwarz, Kiosk-Modus an, Ton stumm. Nach `fadeToBlack + sleepDelay` folgt `pmset sleepnow`. Nur in diesem Zustand löst `didWakeNotification` die Animation aus.
- **booting**: Sperren, Logo, Ladebalken, Schwarz, Aufdecken. Escape-Monitor und Eck-Doppelklick sind aktiv.

Alle zeitversetzten Schritte (`asyncAfter`, Timer) prüfen vor dem Ausführen den aktuellen Zustand. Ein Abbruch mitten in der Animation führt deshalb nicht zu doppeltem Aufräumen.

## Zeitlicher Ablauf

```
t=0        activate()           Ausblenden auf Schwarz (1,2 s)
t≈3,7 s    pmset sleepnow       ── Ruhezustand ──
           didWake              lockScreen(), Fenster ganz nach vorn
+1,8 s                          Logo erscheint
+0,6 s                          Ladebalken erscheint
+12,6 s                         Balken voll, 0,7 s halten
+1,1 s                          Schwarz, dann 0,9 s Aufdecken → Sperrbildschirm
```

## Designentscheidungen

### Echter Sperrbildschirm statt Nachbau
Ein nachgebauter Anmeldebildschirm müsste ein Passwort entgegennehmen. Das wäre ein Sicherheitsrisiko und wirkt wie Phishing. Deshalb sperrt ScheinAus den Mac echt und legt nur die Animation darüber. Am Ende wird die Animation ausgeblendet, und der echte Sperrbildschirm bleibt.

### Fensterebene über `CGShieldingWindowLevel`
Der macOS-Sperrbildschirm liegt auf der Abschirm-Ebene (`CGShieldingWindowLevel()`, unter macOS 26: 2147483628). Das Abdeckfenster liegt eine Stufe darüber (2147483629) und damit unter der Cursor-Ebene (2147483630). Nur so ist die Animation über einer bereits aktiven Sperre zu sehen, etwa wenn macOS schon beim Einschlafen gesperrt hat.

### Ruhezustand statt Ruhezustand-Verhinderung
Der Mac schläft wirklich. Dadurch verhalten sich Deckel, Tasten und Power-Knopf wie bei einem ausgeschalteten Mac: Jede dieser Aktionen „startet“ ihn. Der Stromverbrauch bleibt minimal.

### Kein `lidwake`, kein `sudo`
Frühere Ideen sahen vor, das Aufwachen beim Aufklappen abzuschalten (`pmset lidwake 0`). Das braucht Administratorrechte und passt nicht zum gewünschten Verhalten: Ein ausgeschaltetes MacBook (ab 2016) startet beim Aufklappen. ScheinAus kommt daher ganz ohne Root-Rechte aus.

### Abbruch während der Animation
Tastendrücke kommen bei aktivem Sperrbildschirm wegen *Secure Input* oft nicht bei der App an. Deshalb gibt es neben 2× Escape den Doppelklick in die linke obere Ecke. Mausereignisse gehen an das oberste Fenster unter dem Cursor.

### Einmaligkeit
Nach jedem Durchlauf oder Abbruch steht der Zustand wieder auf `idle`. Es bleibt keine Systemeinstellung verändert zurück. Nur der Ton wird auf den vorherigen Zustand gesetzt.

## Private APIs

| Symbol | Herkunft | Zweck | Verhalten, wenn es fehlt |
|---|---|---|---|
| `SACLockScreenImmediate` | `/System/Library/PrivateFrameworks/login.framework` | Bildschirm sofort sperren | Meldung im Protokoll, keine Sperre |

Private APIs können sich mit jedem macOS-Update ändern. Ein Ersatz über öffentliche Schnittstellen wäre z. B. das Einstellen von „Passwort sofort verlangen“ plus `pmset displaysleepnow`, was aber den Bildschirm ausschaltet.
