/* Daily Stoic — static, no framework. Deutsch (Standard) + English. */
(() => {
  "use strict";

  const LANGS = ["de", "en"];
  const KEY_LANG = "ds.lang";
  const KEY_SAVED = "ds.saved";   // ["10-24", ...]
  const KEY_NOTES = "ds.notes";   // {"10-24": "text", ...}

  const I18N = {
    de: {
      lang: "de",
      appName: "Daily Stoic",
      skip: "Zum Lesen springen",
      navAria: "Hauptnavigation",
      today: "Heute",
      months: "Monate",
      saved: "Gespeichert",
      wordmarkAria: "Daily Stoic, zu heute",
      langSwitch: "Auf Englisch umschalten",
      loading: "Das Buch wird geöffnet …",
      loadError: "Das Buch konnte nicht geöffnet werden. Prüfe deine Verbindung und lade neu.",
      noscript: "Daily Stoic braucht JavaScript, um die heutige Lesung zu öffnen.",
      todayPrefix: "Heute, ",
      forTodayLabel: "Für heute",
      practiceAria: "Übung für heute",
      save: "Merken",
      saved: "Gemerkt",
      removedSaved: "Aus der Merkliste entfernt",
      share: "Teilen",
      copied: "In die Zwischenablage kopiert",
      copyFailed: "Kopieren nicht möglich",
      yourNotes: "Deine Notizen",
      notePlaceholder: "Was verlangt das heute von dir?",
      noteSaved: "Gespeichert",
      saveFailed: "Auf diesem Gerät konnte nicht gespeichert werden",
      otherDays: "Andere Tage",
      prevMonth: "Zurück",
      nextMonth: "Weiter",
      allMonths: "Alle Monate",
      otherMonths: "Andere Monate",
      theYear: "Das Jahr",
      lede: "Zwölf Themen, eines für jeden Monat. Jeder Tag verbindet eine Passage von Marc Aurel, Epiktet oder Seneca mit einer kurzen Reflexion und einer praktischen Übung.",
      colophon: "Die Zitate stammen aus den gemeinfreien englischen Übersetzungen von George Long (Marc Aurel, Epiktet) und Richard M. Gummere (Seneca) und wurden für diese Ausgabe ins Deutsche übertragen.",
      aboutLink: "Über dieses Buch",
      monthsTitle: "Monate",
      savedTitle: "Gespeichert",
      nothingSaved: "Noch nichts gespeichert. Tippe an einem Tag auf „Merken“, um ihn hier zu behalten.",
      daysWithNotes: "Tage mit Notizen",
      hasNotes: "mit Notizen",
      dataHeading: "Deine Notizen und gemerkten Tage",
      dataText: "Sie liegen nur auf diesem Gerät. Exportiere eine Kopie, um sie zu sichern oder auf ein anderes Gerät zu übertragen.",
      exportNotes: "Notizen exportieren",
      importNotes: "Notizen importieren",
      exported: "Notizen exportiert",
      importedOne: "1 Notiz importiert",
      importedMany: "{n} Notizen importiert",
      importFailed: "Diese Datei ist kein Daily-Stoic-Export",
      aboutTitle: "Über dieses Buch",
      aboutBody: `<p>Daily Stoic gibt dir für jeden Tag des Jahres eine kurze Passage – auch am 29. Februar. Die Texte stammen von drei römischen Stoikern:</p>
        <ul>
          <li>Marc Aurel, <em>Selbstbetrachtungen</em></li>
          <li>Epiktet, <em>Gespräche</em> (Auswahl) und <em>Handbüchlein der Moral</em></li>
          <li>Seneca, <em>Briefe an Lucilius</em></li>
        </ul>
        <p>Die englischen Zitate stammen aus den gemeinfreien Übersetzungen von George Long und Richard M. Gummere und wurden für diese Ausgabe ins Deutsche übertragen. Titel, Reflexionen und praktische Übungen sind eigene Texte. Diese App steht in keiner Verbindung zu anderen Büchern ähnlichen Namens.</p>
        <p>Sie funktioniert ohne Verbindung, sobald sie einmal geöffnet wurde. Um sie auf dem Handy zu behalten, nutze <em>Zum Home-Bildschirm hinzufügen</em> im Browser. Notizen und gemerkte Tage bleiben auf deinem Gerät.</p>`,
      edition: "Ausgabe",
    },
    en: {
      lang: "en",
      appName: "Daily Stoic",
      skip: "Skip to reading",
      navAria: "Main",
      today: "Today",
      months: "Months",
      saved: "Saved",
      wordmarkAria: "Daily Stoic, go to today",
      langSwitch: "Switch to German",
      loading: "Opening the book…",
      loadError: "Couldn’t open the book. Check your connection and reload.",
      noscript: "Daily Stoic needs JavaScript to open today’s reading.",
      todayPrefix: "Today, ",
      forTodayLabel: "For today",
      practiceAria: "Practice for today",
      save: "Save",
      saved: "Saved",
      removedSaved: "Removed from saved",
      share: "Share",
      copied: "Copied to clipboard",
      copyFailed: "Couldn’t copy",
      yourNotes: "Your notes",
      notePlaceholder: "What does this ask of you today?",
      noteSaved: "Saved",
      saveFailed: "Couldn’t save on this device",
      otherDays: "Other days",
      prevMonth: "Previous",
      nextMonth: "Next",
      allMonths: "All months",
      otherMonths: "Other months",
      theYear: "The year",
      lede: "Twelve themes, one for each month. Every day pairs a passage from Marcus Aurelius, Epictetus or Seneca with a short reflection and something to practise.",
      colophon: "Quotations from George Long’s translations of Marcus Aurelius and Epictetus and Richard M. Gummere’s translation of Seneca, all in the public domain. German edition translated for this project.",
      aboutLink: "About this book",
      monthsTitle: "Months",
      savedTitle: "Saved",
      nothingSaved: "Nothing saved yet. Tap Save on any day to keep it here.",
      daysWithNotes: "Days with notes",
      hasNotes: "has notes",
      dataHeading: "Your notes and saved days",
      dataText: "They live only on this device. Export a copy to back them up or move them to another phone.",
      exportNotes: "Export notes",
      importNotes: "Import notes",
      exported: "Notes exported",
      importedOne: "Imported 1 note",
      importedMany: "Imported {n} notes",
      importFailed: "That file isn’t a Daily Stoic export",
      aboutTitle: "About this book",
      aboutBody: `<p>Daily Stoic gives you one short passage for each day of the year, including February 29. The passages come from three Roman Stoics:</p>
        <ul>
          <li>Marcus Aurelius, <em>Meditations</em>, translated by George Long</li>
          <li>Epictetus, <em>Discourses</em> (selection) and <em>Enchiridion</em>, translated by George Long</li>
          <li>Seneca, <em>Moral Letters to Lucilius</em>, translated by Richard M. Gummere</li>
        </ul>
        <p>Every quotation was pulled from those public-domain texts by script, word for word. The titles, reflections and practices are original. This app is not affiliated with any other book of a similar name. The German edition translates the quotations and the original texts for this project.</p>
        <p>It works without a connection once opened. To keep it on your phone, use your browser’s <em>Add to Home Screen</em>. Notes and saved days stay on your device.</p>`,
      edition: "Edition",
    },
  };

  const main = document.getElementById("main");
  const toastEl = document.querySelector(".toast");
  const langBtn = document.getElementById("lang-switch");

  let LANG = (() => {
    try {
      const l = localStorage.getItem(KEY_LANG);
      if (LANGS.includes(l)) return l;
    } catch { /* ignore */ }
    const nav = (navigator.language || "de").toLowerCase();
    return nav.startsWith("en") ? "en" : "de";
  })();
  let T = I18N[LANG];
  let DATA = null;       // {version, months:[{month,name,theme,intro,entries:[...]}]}
  let ALL = [];          // flat, Jan 1 .. Dec 31 including Feb 29
  let BY_ID = new Map();
  let lastIndex = null;

  // ------------------------------------------------------------ utilities
  const pad = (n) => String(n).padStart(2, "0");
  const idOf = (m, d) => `${pad(m)}-${pad(d)}`;
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

  function roman(n) {
    const map = [[1000, "M"], [900, "CM"], [500, "D"], [400, "CD"], [100, "C"], [90, "XC"],
      [50, "L"], [40, "XL"], [10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]];
    let out = "";
    for (const [v, s] of map) { while (n >= v) { out += s; n -= v; } }
    return out;
  }

  function todayId() {
    const t = new Date();               // local date, not UTC
    return idOf(t.getMonth() + 1, t.getDate());
  }

  function readJSON(key, fallback) {
    try { const v = JSON.parse(localStorage.getItem(key)); return v ?? fallback; } catch { return fallback; }
  }
  function writeJSON(key, value) {
    try { localStorage.setItem(key, JSON.stringify(value)); return true; } catch { toast(T.saveFailed); return false; }
  }
  const getSaved = () => new Set(readJSON(KEY_SAVED, []));
  const getNotes = () => readJSON(KEY_NOTES, {});

  let toastTimer;
  function toast(msg) {
    toastEl.textContent = msg;
    toastEl.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { toastEl.hidden = true; }, 2200);
  }

  const ICON = {
    save: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 3.5h12v17l-6-4.2-6 4.2z" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/></svg>',
    saved: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 3.5h12v17l-6-4.2-6 4.2z" fill="currentColor" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/></svg>',
    share: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 15V3.5M7.5 8 12 3.5 16.5 8M5 12.5v6.5a1.5 1.5 0 0 0 1.5 1.5h11a1.5 1.5 0 0 0 1.5-1.5v-6.5" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>',
  };

  function setNav(which) {
    document.querySelectorAll("[data-nav]").forEach((a) => {
      if (a.dataset.nav === which) a.setAttribute("aria-current", "page");
      else a.removeAttribute("aria-current");
    });
  }

  function monthName(month) {
    return (DATA && DATA.months[month - 1] && DATA.months[month - 1].name) || "";
  }

  function dateLabel(e) {
    const name = monthName(e.month);
    return LANG === "de" ? `${e.day}. ${name}` : `${name} ${e.day}`;
  }

  function applyChrome() {
    document.documentElement.lang = LANG;
    document.getElementById("skip-link").textContent = T.skip;
    const wordmark = document.getElementById("wordmark");
    wordmark.setAttribute("aria-label", T.wordmarkAria);
    document.getElementById("topnav").setAttribute("aria-label", T.navAria);
    document.getElementById("nav-today").textContent = T.today;
    document.getElementById("nav-months").textContent = T.months;
    document.getElementById("nav-saved").textContent = T.saved;
    langBtn.textContent = LANG === "de" ? "EN" : "DE";
    langBtn.setAttribute("aria-label", T.langSwitch);
    langBtn.setAttribute("lang", LANG === "de" ? "en" : "de");
    const nos = document.getElementById("noscript-msg");
    if (nos) nos.textContent = T.noscript;
  }

  // ------------------------------------------------------------ views
  function renderDay(id, dir) {
    const e = BY_ID.get(id);
    if (!e) { location.replace("#/"); return; }
    const i = ALL.indexOf(e);
    const prev = ALL[(i - 1 + ALL.length) % ALL.length];
    const next = ALL[(i + 1) % ALL.length];
    const isToday = id === todayId();
    const saved = getSaved().has(id);
    const note = getNotes()[id] || "";
    const mo = DATA.months[e.month - 1];
    setNav(isToday ? "today" : "");
    document.title = `${e.title} · ${T.appName}`;

    main.innerHTML = `
      <article class="day enter ${dir ? (dir > 0 ? "from-right" : "from-left") : ""}" aria-labelledby="day-title">
        <span class="numeral" aria-hidden="true">${roman(e.day)}</span>
        <p class="dateline">
          <span>${isToday ? T.todayPrefix : ""}${dateLabel(e)}</span><span class="sep" aria-hidden="true">&middot;</span>
          <a href="#/month/${e.month}">${esc(mo.theme)}</a>
        </p>
        <h1 id="day-title">${esc(e.title)}</h1>
        <blockquote class="quote">
          <p>${esc(e.quote)}</p>
          <footer>&mdash; ${esc(e.cite)}</footer>
        </blockquote>
        <p class="reflection">${esc(e.reflection)}</p>
        <section class="practice" aria-label="${esc(T.practiceAria)}">
          <span class="practice-label">${T.forTodayLabel}</span>
          <p>${esc(e.practice)}</p>
        </section>
        <div class="actions">
          <button class="btn" type="button" data-act="save" aria-pressed="${saved}">${saved ? ICON.saved : ICON.save}<span>${saved ? T.saved : T.save}</span></button>
          <button class="btn" type="button" data-act="share">${ICON.share}<span>${T.share}</span></button>
        </div>
        <div class="notes">
          <label for="note">${T.yourNotes} <span class="status" aria-live="polite"></span></label>
          <textarea id="note" placeholder="${esc(T.notePlaceholder)}" spellcheck="true">${esc(note)}</textarea>
        </div>
        <nav class="pager" aria-label="${esc(T.otherDays)}">
          <a class="prev" href="#/day/${prev.id}" rel="prev"><small>&larr; ${dateLabel(prev)}</small>${esc(prev.title)}</a>
          ${isToday ? "<span></span>" : `<a class="today" href="#/">${T.today}</a>`}
          <a class="next" href="#/day/${next.id}" rel="next"><small>${dateLabel(next)} &rarr;</small>${esc(next.title)}</a>
        </nav>
      </article>`;

    lastIndex = i;
    wireDay(e);
  }

  function wireDay(e) {
    const saveBtn = main.querySelector('[data-act="save"]');
    saveBtn.addEventListener("click", () => {
      const s = getSaved();
      const on = !s.has(e.id);
      on ? s.add(e.id) : s.delete(e.id);
      writeJSON(KEY_SAVED, [...s].sort());
      saveBtn.setAttribute("aria-pressed", String(on));
      saveBtn.innerHTML = `${on ? ICON.saved : ICON.save}<span>${on ? T.saved : T.save}</span>`;
      toast(on ? T.saved : T.removedSaved);
    });

    main.querySelector('[data-act="share"]').addEventListener("click", () => share(e));

    const ta = main.querySelector("#note");
    const status = main.querySelector(".notes .status");
    let t;
    ta.addEventListener("input", () => {
      status.textContent = "";
      clearTimeout(t);
      t = setTimeout(() => {
        const notes = getNotes();
        const v = ta.value;
        if (v.trim()) notes[e.id] = v; else delete notes[e.id];
        if (writeJSON(KEY_NOTES, notes)) status.textContent = T.noteSaved;
      }, 500);
    });
  }

  async function share(e) {
    const url = `${location.origin}${location.pathname}#/day/${e.id}`;
    const text = `„${e.quote}“\n— ${e.cite}`;
    if (navigator.share) {
      try { await navigator.share({ title: `${e.title} · ${T.appName}`, text, url }); return; }
      catch (err) { if (err && err.name === "AbortError") return; }
    }
    try {
      await navigator.clipboard.writeText(`${text}\n${url}`);
      toast(T.copied);
    } catch {
      const ta = document.createElement("textarea");
      ta.value = `${text}\n${url}`; document.body.appendChild(ta); ta.select();
      try { document.execCommand("copy"); toast(T.copied); } catch { toast(T.copyFailed); }
      ta.remove();
    }
  }

  function renderMonths() {
    setNav("months");
    document.title = `${T.monthsTitle} · ${T.appName}`;
    const cur = new Date().getMonth() + 1;
    main.innerHTML = `
      <section class="months">
        <h1 class="page-title">${T.theYear}</h1>
        <p class="lede">${T.lede}</p>
        <ol class="month-list">
          ${DATA.months.map((m) => `
            <li><a href="#/month/${m.month}" class="${m.month === cur ? "current" : ""}">
              <span class="mn" aria-hidden="true">${roman(m.month)}</span>
              <span class="name">${esc(m.name)}</span>
              <span class="theme">${esc(m.theme)}</span>
            </a></li>`).join("")}
        </ol>
        <p class="colophon">${T.colophon} <a href="#/about">${T.aboutLink}</a></p>
      </section>`;
  }

  function renderMonth(m) {
    const mo = DATA.months[m - 1];
    if (!mo) { location.replace("#/months"); return; }
    setNav("months");
    document.title = `${mo.name} · ${T.appName}`;
    const saved = getSaved();
    const tid = todayId();
    main.innerHTML = `
      <section class="month-head">
        <span class="numeral" aria-hidden="true">${roman(m)}</span>
        <h1 class="page-title">${esc(mo.name)}: ${esc(mo.theme)}</h1>
        <p class="intro">${esc(mo.intro)}</p>
        <ol class="day-list">
          ${mo.entries.map((e) => `
            <li><a href="#/day/${e.id}" class="${e.id === tid ? "is-today" : ""}" ${e.id === tid ? 'aria-current="date"' : ""}>
              <span class="dn">${e.day}</span>
              <span class="t">${esc(e.title)}${saved.has(e.id) ? `<span class="mark" aria-label="${esc(T.saved)}">&#9670;</span>` : ""}</span>
            </a></li>`).join("")}
        </ol>
        <nav class="pager" aria-label="${esc(T.otherMonths)}" style="margin-top:2rem">
          <a class="prev" href="#/month/${m === 1 ? 12 : m - 1}"><small>&larr; ${T.prevMonth}</small>${esc(monthName((m + 10) % 12 + 1))}</a>
          <a class="today" href="#/months">${T.allMonths}</a>
          <a class="next" href="#/month/${m === 12 ? 1 : m + 1}"><small>${T.nextMonth} &rarr;</small>${esc(monthName(m % 12 + 1))}</a>
        </nav>
      </section>`;
  }

  function renderSaved() {
    setNav("saved");
    document.title = `${T.savedTitle} · ${T.appName}`;
    const saved = [...getSaved()].filter((id) => BY_ID.has(id));
    const notes = getNotes();
    const noted = Object.keys(notes).filter((id) => BY_ID.has(id) && !saved.includes(id));
    const item = (id) => {
      const e = BY_ID.get(id);
      return `<li><a href="#/day/${id}"><span class="when">${dateLabel(e)}${notes[id] ? ` &middot; ${T.hasNotes}` : ""}</span>
        <span class="t">${esc(e.title)}</span><span class="q">${esc(e.quote)}</span></a></li>`;
    };
    main.innerHTML = `
      <section>
        <h1 class="page-title">${T.savedTitle}</h1>
        ${saved.length ? `<ol class="saved-list">${saved.map(item).join("")}</ol>`
          : `<p class="empty">${T.nothingSaved}</p>`}
        ${noted.length ? `<h2 class="page-title" style="font-size:1.4rem;margin-top:2.2rem">${T.daysWithNotes}</h2>
          <ol class="saved-list">${noted.sort().map(item).join("")}</ol>` : ""}
        <div class="data-tools">
          <h2>${T.dataHeading}</h2>
          <p>${T.dataText}</p>
          <div class="row">
            <button class="btn" type="button" data-act="export">${T.exportNotes}</button>
            <button class="btn" type="button" data-act="import">${T.importNotes}</button>
            <input type="file" accept="application/json,.json" hidden>
          </div>
        </div>
      </section>`;
    main.querySelector('[data-act="export"]').addEventListener("click", exportNotes);
    const file = main.querySelector('input[type="file"]');
    main.querySelector('[data-act="import"]').addEventListener("click", () => file.click());
    file.addEventListener("change", () => importNotes(file.files[0]));
  }

  function exportNotes() {
    const payload = { app: "daily-stoic", exported: new Date().toISOString(), saved: [...getSaved()], notes: getNotes() };
    const blob = new Blob([JSON.stringify(payload, null, 2)], { type: "application/json" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `daily-stoic-notes-${new Date().toISOString().slice(0, 10)}.json`;
    document.body.appendChild(a); a.click(); a.remove();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
    toast(T.exported);
  }

  async function importNotes(f) {
    if (!f) return;
    try {
      const data = JSON.parse(await f.text());
      if (!data || typeof data !== "object" || (!data.notes && !data.saved)) throw new Error("bad file");
      const notes = getNotes();
      let added = 0;
      for (const [id, text] of Object.entries(data.notes || {})) {
        if (!BY_ID.has(id) || typeof text !== "string" || !text.trim()) continue;
        if (!notes[id]) { notes[id] = text; added++; }
        else if (notes[id] !== text && !notes[id].includes(text)) { notes[id] = `${notes[id]}\n\n${text}`; added++; }
      }
      const s = getSaved();
      (data.saved || []).forEach((id) => BY_ID.has(id) && s.add(id));
      writeJSON(KEY_NOTES, notes);
      writeJSON(KEY_SAVED, [...s].sort());
      toast(added === 1 ? T.importedOne : T.importedMany.replace("{n}", String(added)));
      renderSaved();
    } catch {
      toast(T.importFailed);
    }
  }

  function renderAbout() {
    setNav("");
    document.title = `${T.aboutTitle} · ${T.appName}`;
    main.innerHTML = `
      <section class="about">
        <h1 class="page-title">${T.aboutTitle}</h1>
        ${T.aboutBody}
        <p class="colophon">${T.edition} ${esc(DATA.version)}</p>
      </section>`;
  }

  // ------------------------------------------------------------ routing
  function route() {
    const h = location.hash.replace(/^#\/?/, "");
    const [a, b] = h.split("/");
    let dir = 0;
    if (a === "day" && b) {
      const e = BY_ID.get(b);
      if (e && lastIndex !== null) {
        const i = ALL.indexOf(e);
        dir = (i === lastIndex + 1 || (lastIndex === ALL.length - 1 && i === 0)) ? 1
          : (i === lastIndex - 1 || (lastIndex === 0 && i === ALL.length - 1)) ? -1 : 0;
      }
      renderDay(b, dir);
    } else if (a === "months") renderMonths();
    else if (a === "month" && b) renderMonth(parseInt(b, 10));
    else if (a === "saved") renderSaved();
    else if (a === "about") renderAbout();
    else renderDay(todayId(), 0);
    if (dir === 0) window.scrollTo(0, 0); else window.scrollTo({ top: 0 });
  }

  function step(delta) {
    const cur = currentDay();
    if (!cur) return;
    const i = ALL.indexOf(cur);
    const n = ALL[(i + delta + ALL.length) % ALL.length];
    location.hash = `#/day/${n.id}`;
  }

  function currentDay() {
    const h = location.hash.replace(/^#\/?/, "");
    const [a, b] = h.split("/");
    if (a === "day") return BY_ID.get(b);
    if (!a) return BY_ID.get(todayId());
    return null;
  }

  // keyboard
  document.addEventListener("keydown", (ev) => {
    if (ev.target.closest("textarea, input")) return;
    if (ev.altKey || ev.ctrlKey || ev.metaKey) return;
    if (ev.key === "ArrowRight") step(1);
    else if (ev.key === "ArrowLeft") step(-1);
    else if (ev.key === "t" || ev.key === "T") location.hash = "#/";
  });

  // swipe left / right on the day view
  let sx = 0, sy = 0, st = 0;
  main.addEventListener("touchstart", (ev) => {
    if (ev.touches.length !== 1 || ev.target.closest("textarea")) { st = 0; return; }
    sx = ev.touches[0].clientX; sy = ev.touches[0].clientY; st = Date.now();
  }, { passive: true });
  main.addEventListener("touchend", (ev) => {
    if (!st || !currentDay()) return;
    const dx = ev.changedTouches[0].clientX - sx;
    const dy = ev.changedTouches[0].clientY - sy;
    if (Date.now() - st < 700 && Math.abs(dx) > 60 && Math.abs(dx) > Math.abs(dy) * 1.6) step(dx < 0 ? 1 : -1);
    st = 0;
  }, { passive: true });

  // ------------------------------------------------------------ language
  async function loadData(lang) {
    const res = await fetch(`data/entries.${lang}.json`, { cache: "no-cache" });
    if (!res.ok) throw new Error(`entries ${res.status}`);
    return res.json();
  }

  async function setLanguage(lang, { persist = true } = {}) {
    if (!LANGS.includes(lang)) return;
    LANG = lang;
    T = I18N[LANG];
    if (persist) { try { localStorage.setItem(KEY_LANG, LANG); } catch { /* ignore */ } }
    applyChrome();
    try {
      DATA = await loadData(LANG);
    } catch {
      main.innerHTML = `<p class="loading">${T.loadError}</p>`;
      return;
    }
    ALL = DATA.months.flatMap((m) => m.entries);
    BY_ID = new Map(ALL.map((e) => [e.id, e]));
    lastIndex = null;
    route();
  }

  langBtn.addEventListener("click", () => {
    setLanguage(LANG === "de" ? "en" : "de");
  });

  // ------------------------------------------------------------ boot
  async function boot() {
    applyChrome();
    window.addEventListener("hashchange", route);
    try {
      await setLanguage(LANG, { persist: false });
    } catch {
      main.innerHTML = `<p class="loading">${T.loadError}</p>`;
    }
  }

  if ("serviceWorker" in navigator && location.protocol !== "file:") {
    window.addEventListener("load", () => {
      navigator.serviceWorker.register("sw.js").catch(() => {});
    });
  }

  boot();
})();
