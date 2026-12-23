# 🏛️ Daily Stoic – Proxmox VE Installer (deutsche Ausgabe)

Ein-Klick-Installer (LXC, Community-Scripts-Stil) für **[Daily Stoic](https://github.com/ddiazag1/daily-stoic)** – ein ruhiges 366-Tage-Lesebuch mit je einer Passage von Marc Aurel, Epiktet oder Seneca, einer kurzen Reflexion und einer praktischen Übung. Diese Ausgabe ist **vollständig deutsch**: Oberfläche, Monatsthemen, alle 366 Titel, Zitate, Reflexionen und Übungen. Die englische Originalfassung bleibt über den **EN/DE-Umschalter** in der Kopfzeile erreichbar.

Die App ist eine reine statische PWA (kein Backend, keine Datenbank, kein Konto, kein Tracking). Notizen und gemerkte Tage bleiben im Browser (`localStorage`). Im Container liefert **nginx** die Dateien auf Port **8785** aus.

![Vorschaubild der deutschen Web-UI von Daily Stoic](docs/preview.png)

<details>
<summary>Mobile Ansicht (390 × 844)</summary>

![Mobile Ansicht von Daily Stoic](docs/preview-mobile.png)

</details>

## Installation (One-Liner)

Auf dem **Proxmox-VE-Host als root** (Proxmox-Shell oder `sudo -i`):

```bash
bash -c "$(wget -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)"
```

Mit Optionen (direkt hinter dem schließenden Anführungszeichen oder mit `--`):

```bash
bash -c "$(wget -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)" -- --non-interactive --id 150
```

**Was das Script tut:** prüft Storage/Template → legt einen unprivilegierten Debian-13-LXC (Fallback Debian 12, Hostname `daily-stoic`) an → installiert `nginx`, `curl`, `ca-certificates`, `tar` → lädt das `site/`-Verzeichnis dieses Repos (Deutsch + Englisch, Fonts, Icons, PWA) nach `/opt/daily-stoic/site` → schreibt die nginx-Konfiguration (Port 8785, Sicherheits-Header, Manifest-Content-Type) → startet nginx → verifiziert Dienst, Startseite und alle PWA-Assets per HTTP.

### Ressourcen

| Lastprofil | vCPU | RAM | Disk | Hinweis |
|---|---|---|---|---|
| Standard (empfohlen) | 1 | 512 MB | 4 GB | reine statische Dateien (~1,6 MB Site); nginx braucht kaum Ressourcen |
| Viele parallele Zugriffe | 1–2 | 1024 MB | 4 GB | weiterhin rein statisch, kaum CPU/RAM-Bedarf |

Default: **1 vCPU, 512 MB RAM, 512 MB Swap, 4 GB Disk**, unprivileged, `onboot: 1`, DHCP, Port **8785**. Storage: automatisch (Thin-Pool zuerst, aber nur mit 25 %/min. 5 GB Reserve; sonst `dir`/`lvm` mit genug Platz).

### Optionen

```
--update                Vorhandene Installation aktualisieren (Site neu laden + nginx neu starten)
--status                Status der Installation anzeigen (Exit 1, wenn Dienst/HTTP nicht grün)
--uninstall [--yes]     Container stoppen und löschen (Notizen im Browser bleiben unberührt)
--non-interactive       Keine Rückfragen; Defaults / Umgebungsvariablen verwenden
--debug                 Bash-Trace (set -x) für die Fehlersuche
-h, --help              Hilfe

--id <CTID>             Container-ID (Default: pvesh get /cluster/nextid)
--hostname <name>       Container-Hostname (Default: daily-stoic)
--ip <CIDR>             Statische IP, z. B. 10.120.1.50/24 (Default: DHCP)
--gateway <IP>          Gateway für statische IP
--port <n>              Web-Port (Default: 8785, 1024–65535)
--cores <n>             vCPU-Kerne (Default: 1)
--memory <MB>           RAM in MB (Default: 512)
--swap <MB>             Swap in MB (Default: 512)
--disk <GB>             Root-Disk in GB (Default: 4)
--storage <name>        Ziel-Storage (Default: automatisch)
--bridge <name>         Netzwerk-Bridge (Default: vmbr0)
--password <pw>         Root-Passwort im Container (Default: generiert)
```

Umgebungsvariablen: `CTID CPU CORES RAM MEMORY SWAP DISK ROOTFS STORAGE BRIDGE STATIC_IP GATEWAY CT_PASSWORD PORT HOST_PORT TZ UNPRIV`

### Update / Status / Deinstallieren

```bash
# Update (lädt site/ neu, tauscht atomar aus, schreibt nginx-Config neu, restart)
bash -c "$(wget -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)" -- --update --id 150

# Status (CT, IP, nginx, HTTP, Site-Version)
bash -c "$(wget -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)" -- --status --id 150

# Deinstallieren (stoppt und löscht den Container)
bash -c "$(wget -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)" -- --uninstall --id 150 --yes
```

Ohne `--id` findet `--update`/`--status`/`--uninstall` den Container über den Hostnamen `daily-stoic`. Ein erneuter Installations-Lauf auf den eigenen Container startet automatisch das Update.

## Nach dem Einrichten

1. Im Browser öffnen: `http://<CT-IP>:8785/` (URL steht in der Zusammenfassung am Ende der Installation). Die App startet auf dem heutigen Tag (lokales Datum des Browsers).
2. Navigation: Wischen/ Pfeiltasten ←/→, `t` springt zu heute; „Monate“ zeigt das Jahr, „Gespeichert“ Merkliste und Notizen.
3. **EN/DE-Umschalter** oben rechts wechselt Oberfläche und Inhalte zwischen Deutsch und Englisch.
4. Pflicht: **Backup/Snapshot** des Proxmox-Hosts bzw. der bestehenden CTs/VMs vor der Installation; das Script fasst fremde CTs/VMs nicht an.
5. Root-Passwort wird einmal in der Zusammenfassung angezeigt – danach ändern (`pct enter <CTID>` → `passwd`).

## Architektur im Container

```
/opt/daily-stoic/site/        statische PWA (aus diesem Repo)
  ├── index.html, app.js      i18n (DE Standard, EN-Umschalter), Routing, Merkliste/Notizen
  ├── styles.css              Upstream-Design + Mobile-Härtung (overflow-x clip, 16px-Inputs, 40px-Touchziele)
  ├── data/entries.de.json    366 Tage deutsch (aus content/de/*.json gebaut)
  ├── data/entries.en.json    366 Tage englisch (Upstream-Original)
  ├── manifest.webmanifest    PWA-Manifest (deutsch, standalone, Icons 192/512/maskable)
  ├── sw.js                   Service Worker: Precache beider Sprachen, offline-fähig
  ├── fonts/                  Spectral (SIL OFL, lokal eingebunden)
  └── icons/                  SVG, 192, 512, maskable, apple-touch 180
/etc/nginx/sites-available/daily-stoic   nginx-Server (Port 8785, CSP, no-cache)
/etc/daily-stoic.conf          PORT=<port> (vom Installer/Update gelesen)
systemd: nginx.service         Standard-Dienst aus dem Debian-Paket, Autostart aktiviert
```

* Kein Docker, keine Node-/Python-Laufzeit im Container, keine Datenbank. Die Site wird per GitHub-Tarball geladen und atomar ausgetauscht (`site.new` → `site`).
* Sicherheits-Header: `Content-Security-Policy` (self, `style-src 'unsafe-inline'` wegen Inline-Styles der App, `frame-ancestors 'none'`), `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`; alle Antworten `Cache-Control: no-cache` (kleine Site, sichert Updates; der Service Worker übernimmt das Offline-Caching).
* nginx lauscht auf `0.0.0.0:8785` im LAN – keine pauschale Freigabe ins Internet.

## PWA, Offline & „Zum Home-Bildschirm hinzufügen“

* **Offline-first:** Der Service Worker cached App-Shell, Fonts, Icons und **beide** Sprachdateien (`entries.de.json` + `entries.en.json`). Nach einmaligem Online-Öffnen funktioniert die App ohne Netz: Tagesansicht, Monatslisten, Merken, Notizen, Export und Sprachwechsel. Notizen/Merkliste liegen in `localStorage`; der Export/Import in „Gespeichert“ sichert sie als JSON.
* **Secure Context nötig:** Service Worker und der Chrome-Install-Prompt laufen nur über **HTTPS** oder **localhost**. Über `http://<CT-IP>:8785` ist die App vollständig benutzbar (inkl. Merkliste/Notizen), aber **kein** Service Worker/Offline-Cache und kein Install-Prompt. Auf iOS funktioniert „Zum Home-Bildschirm“ über HTTP per Safari-Web-Clip (das Manifest wird gelesen), offline bleibt dort aber aus.
* **Offline auf dem Handy:** dafür einen HTTPS-Reverse-Proxy vor den CT setzen (z. B. Caddy/nginx mit interner CA, Let's Encrypt oder Tailscale) und die App über diese HTTPS-Adresse öffnen. Zum Testen ohne Proxy: `ssh -L 8785:<CT-IP>:8785 root@<PVE-Host>` und im Desktop-Browser `http://localhost:8785/` öffnen (localhost ist Secure Context).
* **Cache-Update:** `tools/build_site.py` stemplet eine Prüfsumme (`VERSION`) aus App-Dateien + Daten in `sw.js`; ein neuer Stand erzeugt einen neuen Cache, alte Caches werden gelöscht. `/api`-Caching gibt es nicht (keine API).

## Bekannte Stolpersteine

* **Notizen hängen an der Adresse:** `localStorage` ist an Origin (Host **und** Port) gebunden. Andere IP/Port = leere Merkliste. Notizen über „Gespeichert → Notizen exportieren“ sichern; beim Umzug dieselbe Adresse (oder eine DHCP-Reservierung) nutzen.
* **Ursprungslizenz des Upstream-Projekts:** `ddiazag1/daily-stoic` hat **keine Lizenzdatei** (Stand 2026-12-23). Die App-Quellen und die englischen Originaltexte (Titel, Reflexionen, Übungen) stammen von dort; die deutschen Übersetzungen wurden für dieses Projekt erstellt. Die hier mitgelieferte `LICENSE` (MIT) gilt nur für den Installer und die deutschen Übersetzungen – vor einer öffentlichen Weiterverbreitung die Rechte am Upstream-Code klären.
* **Zitate:** Die englischen Zitate stammen aus gemeinfreien Übersetzungen (George Long: Marc Aurel/Epiktet; Richard M. Gummere: Seneca) und wurden für diese Ausgabe ins Deutsche übertragen. Die Zuordnung der Zitate zu den Tagen (Schlüssel/Quellen) stammt aus dem Upstream-Projekt.
* **Deutsche Ausgabe = Übersetzung:** „Tägliche Stoa“ ist eine eigenständige deutsche Übertragung; Abweichungen im Ton einzelner Zitate sind möglich. Der englische Originaltext bleibt zum Vergleich über den EN-Umschalter erreichbar.
* **Datum/Zeitzone:** Die App wählt den Tag nach dem lokalen Datum des Browsers, nicht nach der Serverzeit. Der Container steht auf `Europe/Berlin`.
* **Kein Login, keine Sync-Funktion:** Merkliste/Notizen werden nicht zwischen Geräten synchronisiert; dafür Export/Import nutzen.

## Dateien in diesem Repo

```
install/dailystoic.sh          Host-Installer = Ziel des One-Liners
deploy/dailystoic.nginx.conf   nginx-Konfiguration (Quelle der Wahrheit)
site/                          statische PWA (deutsch + englisch, gebaute Daten)
content/en/MM.json             englische Monatsquellen (Upstream)
content/de/MM.json             deutsche Übersetzungen (Quelle der Wahrheit)
content/de/README.md           Übersetzungsleitfaden
tools/build_site.py            validiert content/de, baut data/entries.{de,en}.json, stemplet sw.js
harness/run.sh                 Mock-Harness (38 Cases, 196 Assertions) gegen gemockte Proxmox-/CT-Umgebung
harness/ui_check.py            Playwright-Check (Desktop/Mobile/PWA/Offline, 416 Prüfungen)
docs/preview.png               Vorschaubild Desktop 1440×900
docs/preview-mobile.png        Vorschaubild Mobil 390×844
README.md                      diese Datei
LICENSE                        MIT (Installer + deutsche Übersetzung)
```

## Tests & Verifikation

**Lokal (2026-12-23):**
- `bash -n install/dailystoic.sh` und `shellcheck -S warning install/dailystoic.sh` → sauber
- `python3 tools/build_site.py` → 366 Einträge, 12 Monate, alle Felder geprüft, Version in `sw.js` gestempelt
- `bash harness/run.sh` → **38 Cases, 196 Assertions, 0 Fehler** (Argumente/Validierung, Storage-Parsing KiB/Bytes/Reserve, Template-Arch-Filter + Debian-12-Fallback + Download, CT-ID-Kollision mit VM, One-Liner-Formen `$0`/`--`/Quotes, idempotentes Update, Fehlerkette, Status, Uninstall)
- `BASE_URL=http://localhost:8785 python3 harness/ui_check.py` → **416 Prüfungen, 0 Probleme**: Mobile 320–430 px + Tablet 768 + Desktop 1024–1920 px ohne horizontales Scrollen/Überläufer, Inputs ≥16 px, Touch-Ziele ≥40 px, alle Ansichten inkl. 29.02. und 31.12.; DE-Standard + EN-Umschalter; Merken/Notiz/Persistenz/Export; PWA-Manifest/Icons/Service Worker; Offline-Reload, Offline-Tagesansicht, Offline-Merken, Offline-Sprachwechsel
- Screenshots angesehen (320, 390, 768, 1440 px); `docs/preview.png` + `docs/preview-mobile.png` sind echte UI-Aufnahmen der deutschen Ausgabe

**Live auf Proxmox VE getestet (2026-12-23, ProxSmartHome 10.120.1.11, PVE 9.1.1, Kernel 6.17.2-2-pve):**

- Install über den **veröffentlichten One-Liner** (`raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh`, SHA-256 geprüft) mit `--non-interactive` → **Exit 0**, Installer-Stand `43c8ff3`, Site-Version `9c23cb5f6b`
- CT **119** `daily-stoic` @ **`http://10.120.1.178:8785/`**, unprivileged, `onboot: 1`, `features: nesting=1,keyctl=1`, Storage `local` (Thin-Pool `local-lvm` wegen 25 %-Reserve korrekt übersprungen), 1 vCPU / 512 MB RAM / 512 MB Swap / 4 GB Disk
- `systemctl is-active nginx` = `active`; nginx lauscht auf `0.0.0.0:8785` + `[::]:8785`, Debian-Default-Site entfernt
- HTTP-Checks: `/` 200, `data/entries.de.json` 200, `data/entries.en.json` 200, `manifest.webmanifest` 200 (`Content-Type: application/manifest+json`), `sw.js` 200; CSP/X-Frame-Options/Referrer-Policy/Cache-Control gesetzt
- **Reboot-Test:** `pct reboot 119` → Service wieder `active`, `onboot: 1`, IP unverändert `10.120.1.178`, HTTP 200
- **Update-Test:** derselbe One-Liner mit `--update --id 119` → Exit 0, Site atomar neu geladen, `nginx -t` ok + Restart, Version `9c23cb5f6b`, alle Assets 200
- **Status-Test:** `--status --id 119` und `--status` ohne ID (Hostname-Suche) → Exit 0, CT/IP/Service/HTTP/Version korrekt
- **UI-Check direkt** gegen `http://10.120.1.178:8785`: 409 Prüfungen, 0 Probleme (Mobile 320–430 px, Tablet 768, Desktop 1024–1920 px, DE-Standard + EN-Umschalter, Merken/Notiz/Export, Manifest/Icons; SW/Offline dort erwartungsgemäß übersprungen, da LAN-HTTP kein Secure Context)
- **UI/PWA/Offline-Check per SSH-Tunnel** (`http://localhost:18785`): **416 Prüfungen, 0 Probleme** – Service Worker aktiv, Precache beider Sprachdateien, Offline-Reload, Offline-Tagesansicht (04.07.), Merken offline, Sprachwechsel DE↔EN offline
- **Vorschaubilder** `docs/preview.png` (1440×900) und `docs/preview-mobile.png` (390×844, 3×) sind Live-Aufnahmen dieser Instanz
- CT 119 bleibt als Live-Instanz laufen; Hinweis für Nutzer: PWA-Install/Offline auf dem Handy braucht HTTPS (Reverse-Proxy) oder localhost
