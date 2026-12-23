# Deutsche Übersetzung – Leitfaden

Ziel: Vollständige, natürliche deutsche Ausgabe von **Daily Stoic** (366 Tage). Die englische
Originalfassung bleibt in `site/data/entries.en.json` erhalten; Deutsch ist Standard.

## Eingabe / Ausgabe

- Eingabe: `content/en/MM.json` (Monat M, 28–31 Tage).
- Ausgabe: `content/de/MM.json` – **exakt dasselbe JSON-Schema und dieselbe Reihenfolge**:
  ```json
  {
    "month": 1,
    "name": "Januar",
    "theme": "Was dir gehört",
    "intro": "…",
    "entries": [
      {
        "id": "01-01",
        "month": 1,
        "day": 1,
        "title": "…",
        "quote": "…",
        "cite": "Epiktet, Handbüchlein der Moral 1",
        "src": "E",
        "uid": "E:N1",
        "reflection": "…",
        "practice": "…"
      }
    ]
  }
  ```
- Unverändert übernehmen: `month`, `id`, `day`, `src`, `uid`. Alle anderen Felder übersetzen.
- Gültiges JSON (UTF-8, keine Kommentare, keine trailing commas). Mit
  `python3 -m json.tool content/de/MM.json >/dev/null` prüfen.
- Anzahl und IDs der Einträge müssen exakt mit der Eingabe übereinstimmen.

## Namen und Werktitel (konsistent)

| Englisch | Deutsch |
|---|---|
| Marcus Aurelius, Meditations X.Y | Marc Aurel, Selbstbetrachtungen X.Y |
| Epictetus, Enchiridion N | Epiktet, Handbüchlein der Moral N |
| Epictetus, Discourses | Epiktet, Gespräche |
| Seneca, Letters N / Moral Letters | Seneca, Briefe an Lucilius N |

Monatsnamen: Januar, Februar, März, April, Mai, Juni, Juli, August, September, Oktober,
November, Dezember.

## Stil

- **Anrede:** durchgehend „du“ (klein), direkt, ruhig, klar – wie ein guter Essay, nicht wie
  ein Motivationsposter. Keine Gender-Sternchen/Doppelpunkte; generisches Maskulinum oder
  neutrale Formulierungen.
- **Zitate:** sinngetreu und vollständig aus dem Englischen übersetzen; nichts hinzufügen oder
  weglassen, keine Erklärungen einbauen. Archaisches „thou/thee“ → „du/dich“. „God/gods“ →
  „Gott/Götter“, „Nature“ → „Natur“, „reason“ → „Vernunft“, „opinion“ → „Meinung“,
  „judgment“ → „Urteil“, „impression“ → „Eindruck“, „virtue“ → „Tugend“, „what is in our
  power“ → „was in unserer Macht steht“, „indifferent“ → „gleichgültig“, „providence“ →
  „Vorsehung“, „tranquillity“ → „Seelenruhe“. Zitate dürfen leicht gestrafft werden, wo
  wörtliche Übersetzung unverständlich wäre – aber bedeutungsgleich bleiben.
- **Titel:** kurze, prägnante deutsche Überschrift (2–5 Wörter), kein Satz mit Punkt.
- **Reflexion:** idiomatische deutsche Übertragung des Gedankens (nicht Wort für Wort),
  gleiche Länge wie das Original (ca. 45–65 Wörter), gleiche Beispiele und Bilder beibehalten,
  Schlussgedanke erhalten.
- **Praxis (practice):** knappe, konkrete Handlungsanweisung im Imperativ, höchstens ca. 20
  Wörter, genau eine Übung.
- **Monatsthema (theme):** kurze deutsche Entsprechung (2–6 Wörter), als Überschrift lesbar.
- **Monats-Intro (intro):** vollständig und flüssig übersetzen, gleicher Ton und Umfang.
- Keine englischen Satzreste, keine Anführungszeichen-Experimente: deutsche „…“-Anführungszeichen
  sind im Fließtext erlaubt, im JSON einfach als Unicode-Zeichen.

## Qualitätskontrolle vor Abgabe

1. `python3 -m json.tool content/de/MM.json >/dev/null` läuft fehlerfrei.
2. `jq -e '(.entries|length) == N' content/de/MM.json` (N = Anzahl aus der Eingabe).
3. Feld-für-Feld mit der Eingabe vergleichen: gleiche `id`s in gleicher Reihenfolge, keine
   leeren Felder, kein Feld in Englisch belassen.
4. Stichprobe: 3 Zitate und 3 Reflexionen lesen – klingen sie wie natürliches Deutsch?
