# Drittkomponenten und Lizenzen

Dieses Repository bündelt eine statische PWA. Die folgenden Bestandteile stammen nicht
oder nicht vollständig aus eigener Arbeit:

| Bestandteil | Herkunft | Lizenz / Status | Verwendung |
|---|---|---|---|
| App-Basis (HTML/CSS/JS, Routing, Service Worker, Icons, Manifest) | [ddiazag1/daily-stoic](https://github.com/ddiazag1/daily-stoic) | **Keine Lizenzdatei im Repo** (Stand 2027-01-01) | Grundlage der App; für diese Ausgabe um i18n, Offline-Banner, Fehler-/Retry-Zustand und Mobile-Härtung erweitert |
| Englische Originaltexte (Titel, Reflexionen, Praktiken, Monats-Intros) | ddiazag1/daily-stoic (`content/months/*.yaml`) | Keine Lizenzdatei im Upstream-Repo | Als `content/en/*.json` und `site/data/entries.en.json` enthalten |
| Englische Zitate | George Long, Übersetzung von Marcus Aurelius (*Meditations*, Project Gutenberg #15877) und Epiktet (*Discourses*/*Enchiridion*, Project Gutenberg #10661); Richard M. Gummere, Übersetzung von Senecas *Moral Letters to Lucilius* (Wikisource) | Gemeinfreiheit (Public Domain) | Zitatgrundlage; deutsche Übertragung für diese Ausgabe |
| Schrift „Spectral" (200, 400, 400 italic, 600) | [Google Fonts / Spectral](https://fonts.google.com/specimen/Spectral) | SIL Open Font License 1.1 | Lokal eingebunden in `site/fonts/` |
| Deutsche Übersetzungen (Zitate, Titel, Reflexionen, Praktiken, Monats-Intros, UI-Texte) | Dieses Projekt | MIT (siehe [LICENSE](LICENSE)) | `content/de/*.json`, `site/data/entries.de.json`, `site/i18n.js` |
| Installer, nginx-Konfiguration, Build-/Test-Werkzeuge, README | Dieses Projekt | MIT (siehe [LICENSE](LICENSE)) | `install/`, `deploy/`, `tools/`, `harness/`, `README.md` |

## Hinweise

- Das Upstream-Repo `ddiazag1/daily-stoic` hat keine Lizenzdatei. Ohne ausdrückliche Erlaubnis des Autors sind App-Code und englische Originaltexte rechtlich nicht zur Weiterverbreitung freigegeben. Wer dieses Repository öffentlich betreibt oder weitergibt, muss das mit dem Upstream-Autor klären. Die MIT-Lizenz dieses Repos deckt nur die eigenen Teile (Installer, deutsche Übersetzungen, Werkzeuge).
- Es werden keine externen Dienste, CDNs, Tracker oder Analyse-Werkzeuge eingebunden. Alle Schriften, Icons und Daten liegen lokal im `site/`-Verzeichnis.
- Marken- oder Namensrechte Dritter („Daily Stoic", Autorennamen) werden nicht beansprucht; die App steht in keiner Verbindung zu anderen Büchern ähnlichen Namens.
