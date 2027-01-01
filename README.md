# Daily Stoic – Proxmox VE Installer (deutsche Ausgabe)

Ein-Klick-Installer (LXC, Community-Scripts-Stil) für **[Daily Stoic](https://github.com/ddiazag1/daily-stoic)**: ein 366-Tage-Lesebuch mit je einer Passage von Marc Aurel, Epiktet oder Seneca, einer kurzen Reflexion und einer praktischen Übung. Diese Ausgabe ist vollständig deutsch (Oberfläche, Monatsthemen, alle 366 Titel, Zitate, Reflexionen und Übungen). Die englische Originalfassung bleibt über den EN/DE-Umschalter in der Kopfzeile erreichbar.

Die App ist eine statische PWA ohne Backend, Datenbank, Konto oder Tracking. Notizen und gemerkte Tage bleiben im Browser (`localStorage`). Im Container liefert nginx die Dateien auf Port 8785 aus und beantwortet `GET /health` mit `200 ok`.

![Vorschaubild der deutschen Web-UI von Daily Stoic](docs/preview.png)

<details>
<summary>Mobile Ansicht (390 × 844)</summary>

![Mobile Ansicht von Daily Stoic](docs/preview-mobile.png)

</details>

## Installation (One-Liner)

Auf dem Proxmox-VE-Host als root (Proxmox-Shell oder `sudo -i`):

```bash
bash -c "$(wget --no-cache --no-cookies -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)"
```

Mit Optionen (direkt hinter dem schließenden Anführungszeichen oder mit `--`):

```bash
bash -c "$(wget --no-cache --no-cookies -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)" -- --non-interactive --id 150
```

**Was das Script tut:** prüft Storage und Template, legt einen unprivilegierten Debian-13-LXC (Fallback Debian 12, Hostname `daily-stoic`) an, installiert nginx/curl/ca-certificates/tar, lädt `site/` aus diesem Repo nach `/opt/daily-stoic/site`, schreibt die nginx-Konfiguration (Port 8785, CSP, `/health`, Manifest-Content-Type), startet nginx und prüft Dienst, `/health`, Startseite und PWA-Assets per HTTP.

Interaktiv fragt das Script Container-ID, CPU, RAM, Disk, unprivileged, optionale statische IP und das Root-Passwort **verdeckt** ab (leer = automatisch generieren, mindestens 12 Zeichen). Das Root-Passwort erscheint einmal in der Zusammenfassung und wird im Installer-Log redigiert.

### Ressourcen

| Lastprofil | vCPU | RAM | Disk | Hinweis |
|---|---|---|---|---|
| Standard (empfohlen) | 1 | 1024 MB | 4 GB | statische Dateien (~1,7 MB Site), nginx braucht kaum CPU/RAM |
| Viele parallele Zugriffe | 1–2 | 1024 MB | 4 GB | weiterhin rein statisch |

Default: **1 vCPU, 1024 MB RAM, 512 MB Swap, 4 GB Disk**, unprivileged, `onboot: 1`, DHCP, Port **8785**. Storage: automatisch (Thin-Pool zuerst, aber nur mit 25 % bzw. min. 5 GB Reserve; sonst `dir`/`lvm` mit genug Platz).

### Optionen

```
--update                Vorhandene Installation aktualisieren (Site neu laden + nginx neu starten)
--status                Status anzeigen (CT, IP, nginx, HTTP /, /health, Site-Version)
--uninstall [--yes]     Container stoppen und löschen (Notizen im Browser bleiben unberührt)
--force                 Eigenen Container löschen und frisch aufsetzen (mit --yes ohne Rückfrage)
--non-interactive       Keine Rückfragen; Defaults / Umgebungsvariablen verwenden
--debug                 Bash-Trace (set -x) für die Fehlersuche
-h, --help              Hilfe

--id <CTID>             Container-ID (Default: pvesh get /cluster/nextid)
--hostname <name>       Container-Hostname (Default: daily-stoic)
--ip <CIDR>             Statische IP, z. B. 10.120.1.50/24 (Default: DHCP)
--gateway <IP>          Gateway für statische IP
--port <n>              Web-Port (Default: 8785, 1024–65535)
--cores <n>             vCPU-Kerne (Default: 1)
--memory <MB>           RAM in MB (Default: 1024)
--swap <MB>             Swap in MB (Default: 512)
--disk <GB>             Root-Disk in GB (Default: 4)
--storage <name>        Ziel-Storage (Default: automatisch)
--bridge <name>         Netzwerk-Bridge (Default: vmbr0)
--password <pw>         Root-Passwort im Container (Default: verdeckt abfragen bzw. generieren)
```

Umgebungsvariablen: `CTID CPU CORES RAM MEMORY SWAP DISK ROOTFS STORAGE BRIDGE STATIC_IP GATEWAY CT_PASSWORD PORT HOST_PORT TZ UNPRIV`

### Update / Status / Deinstallieren / Neu aufsetzen

```bash
# Update (lädt site/ neu, tauscht atomar aus, schreibt nginx-Config neu, restart)
bash -c "$(wget --no-cache --no-cookies -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)" -- --update --id 150

# Status (CT, IP, nginx, HTTP /, /health, Site-Version)
bash -c "$(wget --no-cache --no-cookies -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)" -- --status --id 150

# Deinstallieren (stoppt und löscht den Container)
bash -c "$(wget --no-cache --no-cookies -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)" -- --uninstall --id 150 --yes

# Neu aufsetzen (löscht den eigenen Container und installiert frisch)
bash -c "$(wget --no-cache --no-cookies -qLO - https://raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh)" -- --force --yes --id 150
```

Ohne `--id` finden `--update`, `--status`, `--uninstall` und `--force` den Container über den Hostnamen `daily-stoic`. Ein erneuter Installations-Lauf auf den eigenen Container startet das Update. `--force` löscht nur Container mit diesem Hostnamen; fremde Container werden nicht angefasst.

## Produktiv nutzen – Schritt für Schritt

1. **Vorbereiten und sichern:** Vor der Installation Snapshot/Backup des Proxmox-Hosts bzw. der bestehenden CTs/VMs anlegen (`vzdump`), genug Storage-Platz prüfen (`pvesm status`), eine feste IP oder DHCP-Reservierung für den neuen CT einplanen.
2. **Installieren:** One-Liner auf dem Proxmox-Host als root ausführen. Abfragen (ID, CPU/RAM/Disk, unprivileged, IP, Root-Passwort) beantworten. URL, CTID und Root-Passwort aus der Zusammenfassung notieren.
3. **Erster Aufruf:** `http://<CT-IP>:8785/` im Browser öffnen. Die App startet auf dem heutigen Tag (lokales Datum des Browsers). Mit „Monate“ das Jahr durchstöbern, mit „Gespeichert“ Merkliste und Notizen verwalten; der EN/DE-Umschalter oben rechts wechselt die Sprache.
4. **Notizen und Merkliste:** Sie liegen nur im Browser (`localStorage`) und hängen an Host und Port. Über „Gespeichert → Notizen exportieren“ als JSON sichern und auf anderen Geräten importieren. Ein Gerätewechsel per IP-Wechsel macht die alten Notizen unsichtbar, solange die Adresse nicht gleich bleibt.
5. **Netzwerk und HTTPS:** Port 8785 nur im LAN/VPN erreichbar lassen, keine pauschale Freigabe ins Internet. Für Offline-Cache und „Zum Home-Bildschirm“ mit Service Worker (Chrome/Android) ist HTTPS nötig; ein Reverse Proxy (Caddy/nginx mit interner CA, Let's Encrypt oder Tailscale) davor genügt. Über reines HTTP funktioniert die App vollständig, aber ohne Offline-Cache und ohne Install-Prompt; iOS-Safari-Web-Clip funktioniert auch über HTTP.
6. **Root-Passwort:** Das generierte oder gewählte Passwort wird nur einmal angezeigt und nicht im Installer-Log gespeichert. Danach ändern: `pct enter <CTID>` und `passwd`. Für die App selbst gibt es kein Admin-Konto; die Container-Root-Anmeldung ist nur für Wartung nötig.
7. **Backup einrichten und testen:** Der Container enthält nur die ausgelieferte Site. Wichtig sind die Browserdaten der Nutzer (Notizen/Merkliste → JSON-Export). Zusätzlich einen nächtlichen `vzdump`-Job für den CT auf ein zweites Ziel einrichten und einmal eine Wiederherstellung proben.
8. **Updates:** Regelmäßig denselben veröffentlichten One-Liner mit `--update --id <CTID>` ausführen. Vorher ein Backup des CTs anlegen, danach `--status` und einen Aufruf im Browser prüfen. Ein Update ersetzt nur `site/` und die nginx-Konfiguration; Notizen im Browser bleiben unberührt.
9. **Betrieb und Monitoring:** `--status` prüft CT, nginx, `/` und `/health`; bei Problemen `pct exec <CTID> -- systemctl status nginx` und `journalctl -u nginx -n 100`. Einmal `pct reboot <CTID>` testen (Autostart und Erreichbarkeit). Disk-Auslastung und die Site-Version im Status beobachten.
10. **Sicherheit regelmäßig prüfen:** Debian-Pakete im Container aktuell halten (`pct exec <CTID> -- apt-get update && apt-get upgrade`), Root-Passwort ändern, keine unnötigen Ports öffnen, nginx-Zugriff auf das LAN begrenzen.
11. **Deinstallation und Datenlöschung:** `--uninstall --id <CTID> --yes` stoppt und löscht den Container. Die Browserdaten der Nutzer bleiben auf den Endgeräten gespeichert; wer sie löschen will, exportiert oder löscht sie im Browser (Webseitendaten) beziehungsweise löscht die exportierten JSON-Dateien.

## Architektur im Container

```
/opt/daily-stoic/site/        statische PWA (aus diesem Repo)
  ├── index.html              App-Shell, deutsch, Manifest/Icons, Offline-Banner
  ├── i18n.js                 alle UI-Texte Deutsch + English
  ├── app.js                  Routing, Merkliste/Notizen, Sprachwechsel, Fehler-/Retry-Zustand
  ├── styles.css              Upstream-Design + Mobile-Härtung (overflow-x clip, 16px-Inputs, 40px-Touchziele)
  ├── data/entries.de.json    366 Tage deutsch (aus content/de/*.json gebaut)
  ├── data/entries.en.json    366 Tage englisch (Upstream-Original)
  ├── manifest.webmanifest    PWA-Manifest (deutsch, standalone, Icons 192/512/maskable)
  ├── sw.js                   Service Worker: Precache beider Sprachen, offline-fähig
  ├── fonts/                  Spectral (SIL OFL, lokal eingebunden)
  └── icons/                  SVG, 192, 512, maskable, apple-touch 180
/etc/nginx/sites-available/daily-stoic   nginx-Server (Port 8785, /health, CSP, no-cache)
/etc/daily-stoic.conf          PORT=<port> (vom Installer/Update gelesen)
systemd: nginx.service         Standard-Dienst aus dem Debian-Paket, Autostart aktiviert
```

* Kein Docker, keine Node-/Python-Laufzeit im Container, keine Datenbank. Die Site wird per GitHub-Tarball geladen und atomar ausgetauscht (`site.new` → `site`).
* `GET /health` antwortet direkt aus nginx mit `200 ok`, ohne Dateisystemzugriff. Die Verifikation prüft `/health`, `/` und die PWA-Assets (`entries.de.json`, `entries.en.json`, `manifest.webmanifest`, `sw.js`).
* Sicherheits-Header: `Content-Security-Policy` (self, `style-src 'unsafe-inline'` wegen Inline-Styles der App, `frame-ancestors 'none'`), `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`; alle Antworten `Cache-Control: no-cache`.
* nginx lauscht auf `0.0.0.0:8785` im LAN. Die Debian-Default-Site wird entfernt, damit Port 80 nicht zusätzlich erreichbar ist.

## PWA, Offline und „Zum Home-Bildschirm hinzufügen“

* **Offline-first:** Der Service Worker cached App-Shell, `i18n.js`, Fonts, Icons und beide Sprachdateien (`entries.de.json` + `entries.en.json`). Nach einmaligem Online-Öffnen funktioniert die App ohne Netz: Tagesansicht, Monatslisten, Merken, Notizen, Export und Sprachwechsel. Ein sichtbarer Offline-Banner („Offline – gespeicherte Ausgabe“) meldet den Zustand; er verschwindet automatisch, sobald die Verbindung zurück ist. Notizen/Merkliste liegen in `localStorage`, der JSON-Export in „Gespeichert“ sichert sie.
* **Fehlerzustand:** Kann das Buch nicht geladen werden, zeigt die App eine deutsche Meldung mit „Erneut versuchen“-Button. Der leere Zustand von „Gespeichert“ führt mit „Heute lesen“ zurück zur Tagesansicht.
* **Secure Context nötig:** Service Worker und Chrome-Install-Prompt laufen nur über HTTPS oder localhost. Über `http://<CT-IP>:8785` ist die App vollständig benutzbar (inkl. Merkliste/Notizen), aber ohne Service Worker, Offline-Cache und Install-Prompt. Auf iOS funktioniert „Zum Home-Bildschirm“ per Safari-Web-Clip auch über HTTP, offline bleibt dort aber aus.
* **Offline auf dem Handy:** Dafür einen HTTPS-Reverse-Proxy vor den CT setzen (Caddy/nginx mit interner CA, Let's Encrypt oder Tailscale) und die App über diese HTTPS-Adresse öffnen. Test ohne Proxy: `ssh -L 8785:<CT-IP>:8785 root@<PVE-Host>`, dann `http://localhost:8785/` im Desktop-Browser öffnen.
* **Cache-Update:** `tools/build_site.py` stemplet eine Prüfsumme aus App-Dateien und Daten in `sw.js`; ein neuer Stand erzeugt einen neuen Cache, alte Caches werden gelöscht. Es gibt keine API und keine Auth-Daten im Cache.

## Bekannte Stolpersteine

* **Notizen hängen an der Adresse:** `localStorage` ist an Origin (Host und Port) gebunden. Andere IP/Port = leere Merkliste. Notizen über „Gespeichert → Notizen exportieren“ sichern und beim Umzug dieselbe Adresse (oder eine DHCP-Reservierung) nutzen.
* **Ursprungslizenz des Upstream-Projekts:** `ddiazag1/daily-stoic` hat keine Lizenzdatei (Stand 2027-01-01). App-Quellen und englische Originaltexte stammen von dort; die deutschen Übersetzungen wurden für dieses Projekt erstellt. Die `LICENSE` (MIT) gilt für Installer und deutsche Übersetzungen. Vor öffentlicher Weiterverbreitung die Rechte am Upstream-Code klären.
* **Zitate:** Die englischen Zitate stammen aus gemeinfreien Übersetzungen (George Long: Marc Aurel/Epiktet; Richard M. Gummere: Seneca) und wurden für diese Ausgabe ins Deutsche übertragen. Die Zuordnung der Zitate zu den Tagen stammt aus dem Upstream-Projekt.
* **Deutsche Ausgabe ist eine Übersetzung:** Abweichungen im Ton einzelner Zitate sind möglich; der englische Originaltext bleibt über den EN-Umschalter erreichbar.
* **Datum und Zeitzone:** Die App wählt den Tag nach dem lokalen Datum des Browsers, nicht nach der Serverzeit. Der Container steht auf `Europe/Berlin`.
* **Kein Login, keine Synchronisierung:** Merkliste und Notizen werden nicht zwischen Geräten abgeglichen; dafür Export/Import nutzen.

## Rechtliches

* **Lizenz:** MIT für Installer und deutsche Übersetzungen, siehe [LICENSE](LICENSE). Upstream-App und englische Originaltexte: [ddiazag1/daily-stoic](https://github.com/ddiazag1/daily-stoic), ohne Lizenzdatei; Rechte am Upstream-Code vor Weiterverbreitung klären.
* **Drittkomponenten:** siehe [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Enthalten sind die App-Basis und englische Texte aus dem Upstream-Repo, gemeinfreie englische Zitate (George Long, Richard M. Gummere) und die Schrift Spectral (SIL Open Font License 1.1). Alle Assets werden lokal ausgeliefert; keine externen CDNs, Fonts, Tracker oder Telemetrie.
* **Datenschutz:** Die App läuft vollständig lokal im Container und im Browser. Es gibt keine Konten, keine Cookies, kein Analytics und keine Server-Logs mit personenbezogenen Daten (nginx-Zugriffslogs enthalten nur technische Verbindungsdaten). Notizen und Merkliste bleiben ausschließlich im `localStorage` des Browsers; Export und Löschung erfolgen dort. Der Container selbst speichert keine Nutzerdaten.
* **Betrieb:** Nur im eigenen Netz oder VPN betreiben. Öffentliche oder gewerbliche Bereitstellung (Impressum, Datenschutzerklärung, AVV, TOM) liegt in der Verantwortung des Betreibers.
* **Haftung:** Die Software wird ohne Gewähr bereitgestellt; Nutzung auf eigene Verantwortung. Keine Rechtsberatung.

## Aufbau und Erweiterung

```
install/dailystoic.sh          Host-Installer (Argumente, Storage/Template, Container, nginx, Verify, Update/Status/Uninstall/Force)
deploy/dailystoic.nginx.conf   nginx-Konfiguration als Vorlage (der Installer schreibt sie mit Port/Pfaden)
site/                          statische PWA; wird 1:1 nach /opt/daily-stoic/site kopiert
content/en/MM.json             englische Monatsquellen (Upstream-Stand)
content/de/MM.json             deutsche Übersetzungen, Quelle der Wahrheit für die deutsche Ausgabe
content/de/README.md           Übersetzungsleitfaden (Schema, Namenskonventionen, Stil, Qualitätskontrolle)
tools/build_site.py            validiert content/de gegen content/en, baut site/data/entries.{de,en}.json, stemplet sw.js
harness/run.sh                 Mock-Harness gegen gemockte Proxmox-/CT-Umgebung (pct/pvesm/pveam/qm/curl/nginx/systemctl/apt)
harness/ui_check.py            Playwright-Check: Desktop, Mobile, Funktion, Sprache, Fehlerzustand/Retry, PWA, Offline
docs/                          Vorschaubilder der Live-UI
```

**Eine Tagesübersetzung ändern:** `content/de/MM.json` bearbeiten (Titel, `quote`, `cite`, `reflection`, `practice`), dann `python3 tools/build_site.py` ausführen. Das Script prüft 12 Monate, 366 Tage, identische IDs und Feldreihenfolge, nicht-leere Felder, Wortlängen und englische Reste in `cite` und bricht bei Fehlern mit Liste ab. Danach `sw.js`-Version und `site/data/entries.de.json` aktualisieren sich automatisch.

**UI-Text ändern:** `site/i18n.js` enthält beide Sprachen (`de`/`en`); neue Schlüssel in beiden Blöcken ergänzen und in `app.js` über `T.<schlüssel>` verwenden. Layout in `site/styles.css`, Routing/Logik in `site/app.js`. Neue Seiten über die bestehende Hash-Route (`route()`), neue Icons zusätzlich im Manifest und in `sw.js` eintragen.

**Tests und Gates:**

```bash
bash -n install/dailystoic.sh && shellcheck -S warning install/dailystoic.sh
python3 tools/build_site.py
bash harness/run.sh                                  # Mock-PVE-Harness (Exit 0 = grün)
python3 -m http.server 8785 --bind 127.0.0.1 --directory site &
BASE_URL=http://localhost:8785 python3 harness/ui_check.py
```

Nach jeder Änderung an `site/` muss `tools/build_site.py` laufen, damit Version und Cache-Name in `sw.js` stimmen. Nach Änderungen an Installer oder nginx-Konfiguration den Mock-Harness laufen lassen; vor einem Release den veröffentlichten One-Liner auf ProxSmartHome testen (Install, Reboot, Update, Status, UI/PWA/Offline).

## Dateien in diesem Repo

```
install/dailystoic.sh          Host-Installer = Ziel des One-Liners
deploy/dailystoic.nginx.conf   nginx-Konfiguration (Quelle der Wahrheit)
site/                          statische PWA (deutsch + englisch, gebaute Daten)
content/en/MM.json             englische Monatsquellen (Upstream)
content/de/MM.json             deutsche Übersetzungen (Quelle der Wahrheit)
content/de/README.md           Übersetzungsleitfaden
tools/build_site.py            validiert content/de, baut data/entries.{de,en}.json, stemplet sw.js
harness/run.sh                 Mock-Harness (43 Cases, 236 Assertions)
harness/ui_check.py            Playwright-Check (Desktop/Mobile/PWA/Offline/Retry, 421 Prüfungen)
docs/preview.png               Vorschaubild Desktop 1440×900
docs/preview-mobile.png        Vorschaubild Mobil 390×844
README.md                      diese Datei
LICENSE                        MIT (Installer + deutsche Übersetzung)
THIRD_PARTY_NOTICES.md         Drittkomponenten und ihre Lizenzen
```

## Tests und Verifikation

**Lokal (2027-01-01):**
- `bash -n install/dailystoic.sh` und `shellcheck -S warning install/dailystoic.sh` → sauber
- `python3 tools/build_site.py` → 366 Einträge, 12 Monate, alle Felder geprüft, Version in `sw.js` gestempelt
- `bash harness/run.sh` → **43 Cases, 236 Assertions, 0 Fehler** (Argumente/Validierung, Storage-Parsing KiB/Bytes/Reserve, Template-Arch-Filter + Debian-12-Fallback + Download, CT-ID-Kollision mit VM, One-Liner-Formen, idempotentes Update, `--force` inkl. Schutz fremder CTs und `--yes`-Pflicht, Hostname-Guard bei `--update/--status/--uninstall --id`, `/health`, Passwort-Log-Redaktion, Fehlerkette, Status, Uninstall)
- `BASE_URL=http://localhost:8785 python3 harness/ui_check.py` → **421 Prüfungen, 0 Probleme**: Mobile 320–430 px + Tablet 768 + Desktop 1024–1920 px ohne horizontales Scrollen/Überläufer, Inputs ≥16 px, Touch-Ziele ≥40 px, alle Ansichten inkl. 29.02. und 31.12.; DE-Standard + EN-Umschalter; Merken/Notiz/Persistenz/Export; Empty-State-Aktion; Fehlerzustand mit Retry; PWA-Manifest/Icons/Service Worker; Offline-Banner, Offline-Reload, Offline-Tagesansicht, Offline-Merken, Offline-Sprachwechsel
- Screenshots angesehen (320, 390, 768, 1440 px); `docs/preview.png` + `docs/preview-mobile.png` sind echte UI-Aufnahmen der deutschen Ausgabe

**Live auf Proxmox VE getestet (2027-01-01, ProxSmartHome 10.120.1.11, PVE 9.1.1, Kernel 6.17.2-2-pve):**

- Install über den **veröffentlichten One-Liner** (`raw.githubusercontent.com/HatchetMan111/DailyStoicServer/main/install/dailystoic.sh`, SHA-256 geprüft) mit `--non-interactive` → **Exit 0**, Installer-Stand `cc77e7e`, Site-Version `d5dba5c13f`. Hinweis: Der frühere CT 119 gehört inzwischen zu einem anderen Projekt; der Live-Test lief auf einem frisch angelegten CT **122**.
- CT **122** `daily-stoic` @ **`http://10.120.1.212:8785/`**, unprivileged, `onboot: 1`, `features: nesting=1,keyctl=1`, Storage `local` (Thin-Pool `local-lvm` mit 19,5 GB frei verletzt die 25 %-Reserve und wurde korrekt übersprungen), 1 vCPU / 1024 MB RAM / 512 MB Swap / 4 GB Disk
- `systemctl is-active nginx` = `active`; `/health` = `200 ok` (`text/plain`), `/` = 200, `i18n.js`, `entries.de.json`, `entries.en.json`, `manifest.webmanifest` (`application/manifest+json`), `sw.js` = 200; Debian-Default-Site entfernt
- **Passwort-Log:** Root-PW erscheint einmal in der Terminalausgabe; im Installer-Log steht nur „(nicht protokolliert – nur Terminalausgabe)“ (per `grep` geprüft)
- **Reboot-Test:** `pct reboot 122` → Service wieder `active`, `onboot: 1`, IP unverändert, HTTP 200, `/health` ok
- **Update-Test:** derselbe One-Liner mit `--update --id 122` → Exit 0, Site atomar neu geladen, `nginx -t` ok + Restart, `Healthcheck` + `/` + alle Assets 200, Version `d5dba5c13f`
- **Status-Test:** `--status --id 122` und `--status` ohne ID (Hostname-Suche) → Exit 0, inkl. `Health : 200`
- **Hostname-Guard live:** `--status --id 119` auf den fremden Container `openworkspace` → Exit 1 mit Meldung „gehört zu 'openworkspace', nicht zu Daily Stoic. Nichts geändert.“
- **`--force` live:** `--force --yes --id 122 --non-interactive` → löscht den eigenen CT, legt ihn frisch an (neue IP `10.120.1.212`), Exit 0, `/health` 200, Site-Version und Assets grün
- **UI-Check direkt** gegen `http://10.120.1.212:8785`: **412 Prüfungen, 0 Probleme** (Mobile 320–430 px, Tablet 768, Desktop 1024–1920 px, DE/EN, Fehlerzustand/Retry, Empty-State; SW/Offline dort erwartungsgemäß übersprungen, da LAN-HTTP kein Secure Context)
- **UI/PWA/Offline-Check per SSH-Tunnel** (`http://localhost:18787`): **421 Prüfungen, 0 Probleme** – Service Worker aktiv, Precache beider Sprachen inkl. `i18n.js`, Offline-Banner sichtbar/verschwindet wieder, Offline-Reload, Offline-Tagesansicht (04.07.), Merken offline, Sprachwechsel DE↔EN offline
- **Vorschaubilder** `docs/preview.png` (1440×900) und `docs/preview-mobile.png` (390×844, 3×) sind Live-Aufnahmen der Instanz
- CT 122 bleibt als Live-Instanz laufen. Für PWA-Install/Offline auf dem Handy ist HTTPS (Reverse-Proxy) oder localhost nötig; über LAN-HTTP ist die App vollständig nutzbar.
