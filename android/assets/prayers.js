/* Shared Uzbek prayer timetable and personal reminders. All calendar calculations use Tashkent time. */
(function () {
  'use strict';
  const names = ['Bomdod', 'Quyosh', 'Peshin', 'Asr', 'Shom', 'Xufton'];
  const months = ['yanvar', 'fevral', 'mart', 'aprel', 'may', 'iyun', 'iyul', 'avgust', 'sentabr', 'oktabr', 'noyabr', 'dekabr'];
  const weekdayNames = ['yakshanba', 'dushanba', 'seshanba', 'chorshanba', 'payshanba', 'juma', 'shanba'];
  const weekdays = [[1,'Du'],[2,'Se'],[3,'Ch'],[4,'Pa'],[5,'Ju'],[6,'Sh'],[0,'Ya']];
  const minute = 60000, dayMs = 86400000, tz = 5 * 3600000;
  const clockPattern = /^(?:[01][0-9]|2[0-3]):[0-5][0-9]$/;
  const today = () => dayKey(Date.now());
  const esc = v => App.esc(String(v));
  const byId = id => document.getElementById(id);
  const minDay = '2000-01-01', maxDay = '2100-12-31';
  function dayKey(at) { return new Date(at + tz).toISOString().slice(0, 10); }
  function midnight(day) { return Date.parse(day + 'T00:00:00+05:00'); }
  function plusDays(day, n) { return dayKey(midnight(day) + n * dayMs); }
  function validDay(day) {
    return typeof day === 'string' && /^\d{4}-\d\d-\d\d$/.test(day) &&
      Number.isFinite(midnight(day)) && dayKey(midnight(day)) === day;
  }
  function allowedDay(day) { return validDay(day) && day >= minDay && day <= maxDay; }
  function weekday(day) { return new Date(midnight(day) + tz).getUTCDay(); }
  function timeString(at) { return new Date(at + tz).toISOString().slice(11, 16); }
  function inMinutes(clock) { return Number(clock.slice(0, 2)) * 60 + Number(clock.slice(3)); }
  function dateLabel(day, year = true) {
    return Number(day.slice(8)) + '-' + months[Number(day.slice(5, 7)) - 1] + (year ? ' ' + day.slice(0, 4) : '');
  }
  function numericDate(day) { return day.split('-').reverse().join('.'); }
  function remaining(at, now) {
    const n = Math.max(0, Math.ceil((at - now) / minute));
    return [n >= 60 ? Math.floor(n / 60) + ' soat' : '', n % 60 || !n ? (n % 60) + ' daqiqa' : ''].filter(Boolean).join(' ') + ' qoldi';
  }
  function on(id, event, handler) { const el = byId(id); if (el) el.addEventListener(event, handler); }
  const icon = (name, size = 20) => App.glyph(name,size);
  function page(title, html, back, style = {}) {
    App.page(title, '<div class="pr-view">' + html + '</div>', back);
    App.chrome(Object.assign({kind:back ? 'sheet' : 'root'},style));
  }
  function saveAction(label, run, disabled = false) { return {text:label,label,run,disabled}; }
  function closeDialogs() {
    document.querySelectorAll('dialog:is(.pr-dialog,.pr-menu,.pr-alert)[open]').forEach(dialog => dialog.close());
  }
  function modal(title, html, setup, short = false) {
    const dlg = document.createElement('dialog');
    dlg.className = 'pr-dialog' + (short ? ' pr-short' : '');
    dlg.setAttribute('aria-label',title);
    dlg.innerHTML = '<div class="pr-handle"></div><div class="pr-dialog-head"><button type="button" aria-label="Yopish">' +
      icon('close') + '</button><strong>' + esc(title) + '</strong></div><div class="pr-dialog-body">' + html + '</div>';
    document.body.appendChild(dlg);
    function close() { dlg.close(); }
    dlg.querySelector('button').onclick = close;
    dlg.addEventListener('close',() => dlg.remove(),{once:true});
    dlg.onclick = e => { if (e.target === dlg && e.clientY < dlg.getBoundingClientRect().top) close(); };
    setup(dlg,close); dlg.showModal();
  }
  function pickerMenu(button, list, selected, choose) {
    const dlg = document.createElement('dialog');
    dlg.className = 'pr-menu';
    dlg.setAttribute('aria-label',button.getAttribute('aria-label') || 'Tanlash');
    dlg.innerHTML = list.map(([val,title],i) => '<button data-choice="' + i + '"><span>' + esc(title) + '</span>' +
      (String(val) === String(selected) ? icon('check',16) : '') + '</button>').join('');
    document.body.appendChild(dlg); dlg.showModal();
    const rect = button.getBoundingClientRect();
    const top = rect.bottom + 5;
    dlg.style.top = (top + dlg.offsetHeight < window.innerHeight ? top : Math.max(12,rect.top - dlg.offsetHeight - 5)) + 'px';
    dlg.style.right = Math.max(12,window.innerWidth - rect.right) + 'px';
    dlg.onclick = e => {
      const row = e.target.closest('[data-choice]');
      if (row) { const choice = list[Number(row.dataset.choice)][0]; dlg.close(); choose(choice); }
      else if (e.target === dlg) dlg.close();
    };
    dlg.addEventListener('close',() => dlg.remove(),{once:true});
  }
  function stepper(id, label) {
    return '<div class="pr-stepper" role="group" aria-label="' + esc(label) + '"><button aria-label="' + esc(label) +
      ' kamaytirish" data-step="-1" id="' + id + '-less">−</button><button aria-label="' + esc(label) +
      ' oshirish" data-step="1" id="' + id + '-more">+</button></div>';
  }
  function row(label, value) {
    return '<div class="pr-pair"><span>' + esc(label) + '</span><strong>' + esc(value) + '</strong></div>';
  }
  function action(id, label, cls = '') { return '<button type="button" id="' + id + '" class="' + cls + '">' + esc(label) + '</button>'; }

  let catalog = [], regions = [], catalogTask;
  async function loadRegions() {
    if (!catalogTask) {
      catalogTask = App.asset('content/prayer/prayer-regions.json').then(raw => {
        catalog = JSON.parse(raw);
        regions = [].concat(...catalog.map(group => group.regions));
      }).catch(() => { catalogTask = null; });
    }
    await catalogTask;
  }
  function selectedRegion() {
    const id = App.get('namoz.region', 'Toshkent');
    return regions.find(r => r.id === id) || regions[0];
  }
  const prefsKey = 'namoz.prayerPreferences';
  const defaultPref = {offset: 0, reminder: 0, signal: 'off'};
  const prefs = () => App.get(prefsKey, {});
  function preference(all, name) { return Object.assign({}, defaultPref, all[name]); }

  const mem = new Map(), downloads = new Map(), seeds = new Map(), failedAt = new Map();
  const storeKey = (slug, period) => 'namoz.month.' + slug + '.' + period;
  function getMonth(slug, period) {
    const key = storeKey(slug, period);
    if (!mem.has(key)) {
      let record;
      try { record = App.get(key, null); } catch (_) { /* Refresh a damaged cache from the source. */ }
      const rows = {};
      for (const [day,times] of Object.entries(record && record.rows || {})) {
        if (validDay(day) && day.slice(0,7) === period && validTimes(times)) rows[day] = times;
      }
      mem.set(key, {updated:record && Number.isFinite(record.updated) ? record.updated : 0,rows,saved:true});
    }
    return mem.get(key);
  }
  function validTimes(times) {
    return Array.isArray(times) && times.length === names.length &&
      times.every((v,i) => typeof v === 'string' && clockPattern.test(v) && (!i || v > times[i-1]));
  }
  function validatedRows(raw, slug, period) {
    const json = JSON.parse(raw);
    if (!json.meta || !json.meta.region || json.meta.region.slug !== slug || json.meta.ym !== period ||
      !Array.isArray(json.period_table) || !json.period_table.length) throw Error('Invalid prayer month');
    const rows = {};
    for (const entry of json.period_table) {
      if (typeof entry.date !== 'string' || !/^\d\d\.\d\d\.\d{4}$/.test(entry.date)) throw Error('Invalid prayer date');
      const day = entry.date.split('.').reverse().join('-');
      if (rows[day] || !validDay(day) || day.slice(0, 7) !== period) throw Error('Invalid prayer date');
      const times = names.map(name => entry.times[name.toLowerCase()]);
      if (!validTimes(times)) throw Error('Invalid prayer times');
      rows[day] = times;
    }
    return rows;
  }
  function saveMonth(slug, period, rows, online) {
    const old = getMonth(slug, period), key = storeKey(slug, period);
    const record = {
      rows: online ? Object.assign({}, old.rows, rows) : Object.assign({}, rows, old.rows),
      updated: online ? Date.now() : old.updated, saved:true
    };
    mem.set(key, record);
    try { App.set(key, record); } catch (_) { record.saved = false; }
  }
  async function seedMonth(slug, period) {
    if (slug !== 'toshkent-shahri' || !['2026-11','2026-12','2027-01','2027-02'].includes(period)) return;
    if (!seeds.has(period)) {
      seeds.set(period, App.asset('prayer-seed/' + slug + '/' + period + '.json')
        .then(raw => saveMonth(slug, period, validatedRows(raw, slug, period), false))
        .catch(() => { seeds.delete(period); }));
    }
    await seeds.get(period);
  }
  async function loadMonth(slug, period, days, force) {
    await seedMonth(slug, period);
    const key = storeKey(slug, period), old = getMonth(slug, period), now = Date.now();
    if (!force && (now - (failedAt.get(key) || 0) < minute ||
        (now - old.updated < 60 * minute && days.every(day => old.rows[day])))) return;
    if (!downloads.has(key)) {
      const task = (async () => {
        try {
          const url = 'https://namoz-vaqti.uz/?region=' + encodeURIComponent(slug) + '&lang=lotin&period=' + period + '&format=json';
          const rows = validatedRows(await App.remote(url), slug, period);
          saveMonth(slug, period, rows, true);
          failedAt.delete(key);
        } catch (_) { failedAt.set(key, Date.now()); }
      })();
      downloads.set(key, task);
      try { await task; } finally { downloads.delete(key); }
    } else { await downloads.get(key); }
  }
  function groupDays(days) {
    const periods = new Map();
    for (const day of new Set(days)) {
      if (!validDay(day)) continue;
      const period = day.slice(0, 7);
      if (!periods.has(period)) periods.set(period, []);
      periods.get(period).push(day);
    }
    return periods;
  }
  async function ensureFor(region, days, force = false) {
    if (!region) return;
    const queue = [...groupDays(days)];
    // Many manually selected dates can span years. Bound concurrent connections.
    async function worker() {
      while (queue.length) {
        const [period, wanted] = queue.shift();
        await loadMonth(region.slug, period, wanted, force);
      }
    }
    await Promise.all(Array.from({length: Math.min(3, queue.length)}, worker));
  }
  function prayerTime(region, day, name, all) {
    if (!region || !validDay(day)) return null;
    const times = getMonth(region.slug, day.slice(0, 7)).rows[day];
    const clock = times && times[names.indexOf(name)];
    return clock && clockPattern.test(clock) ? midnight(day) + (inMinutes(clock) + preference(all, name).offset) * minute : null;
  }
  window.PrayerTimes = {
    wheel,
    async ensure(days) { await loadRegions(); await ensureFor(selectedRegion(), days); },
    time(day, name) { return prayerTime(selectedRegion(), day, name, prefs()); }
  };
  function futurePrayers(region, day, all, now) {
    return [day, plusDays(day, 1)].flatMap(key => names.filter(name => name !== 'Quyosh').map(name =>
      ({day: key, name, at: prayerTime(region, key, name, all)}))).filter(v => v.at && v.at > now).sort((a,b) => a.at - b.at);
  }
  const permission = () => typeof App.permissions === 'function' ? App.permissions() : {notifications: true, exact: true};
  function requestNotifications() { if (App.requestNotifications) App.requestNotifications(); }
  function checkPermissionForAlarm() {
    if (!permission().notifications) requestNotifications();
    else if (!permission().exact && App.requestExact) App.requestExact();
  }

  let prayerScreen = '', prayerRun = 0, prayerTimer = 0, coverage = [];
  const signals = [['off','O‘chiq'],['silent','Ovozsiz xabar'],['chime','Qisqa ovoz'],['alarm','Uyg‘otuvchi signal']];
  const iconPaths = [
    'M2 15h20M4 18.5h16M2 22h20M7 15a5 5 0 1 1 10 0M12 2v3M4.6 5l2 2M19.4 5l-2 2M1.8 11h2.5M19.7 11h2.5',
    'M1 20h22M7 16a5 5 0 0 1 10 0ZM12 8V1.5m-3 3 3-3 3 3M3.3 8l2.2 2M20.7 8l-2.2 2M1.5 15h2.7M19.8 15h2.7',
    'M16 12a4 4 0 1 1-8 0 4 4 0 0 1 8 0ZM12 2v3m0 14v3M2 12h3m14 0h3M5 5l2 2m10 10 2 2M5 19l2-2M17 7l2-2',
    'M15.5 12a3.5 3.5 0 1 1-7 0 3.5 3.5 0 0 1 7 0ZM12 3v2m0 14v2M3 12h2m14 0h2M6 6l1 1m10 10 1 1M6 18l1-1M17 7l1-1',
    'M1 20h22M7 16a5 5 0 0 1 10 0ZM12 1.5V8m-3-3 3 3 3-3M3.3 8l2.2 2M20.7 8l-2.2 2M1.5 15h2.7M19.8 15h2.7',
    'M19.5 15.5A8 8 0 0 1 8.5 4.5a8.5 8.5 0 1 0 11 11ZM17 2v4m-2-2h4M21 7v2m-1-1h2'
  ];
  const lineIcon = path => '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="' + path + '"/></svg>';
  const prayerVisible = () => App.active === 'namoz' && prayerScreen === 'home' && !!byId('pr-home');
  async function syncPrayers(force = false) {
    const run = ++prayerRun;
    if (!App.enabled('namoz')) { coverage = []; App.notifyPlan('namoz', []); return; }
    await loadRegions();
    if (run !== prayerRun) return;
    const region = selectedRegion(), day = today();
    const nextMonth = dayKey(Date.UTC(Number(day.slice(0,4)), Number(day.slice(5,7)), 1));
    const all = prefs(), alerts = names.some(n => { const v = preference(all,n); return v.reminder || v.signal !== 'off'; });
    if (!region) { if (prayerVisible()) renderPrayers(); return; }
    const days = Array.from({length:30}, (_,i) => plusDays(day, i));
    days.push(nextMonth);
    await Promise.all([...groupDays(days).keys()].map(period => seedMonth(region.slug, period)));
    if (run !== prayerRun) return;
    updatePrayerWidget(region, days.slice(0,30), all);
    if (prayerVisible()) renderPrayers();
    // Show today's result before next-month prefetch completes.
    await ensureFor(region, [day], force);
    if (run !== prayerRun) return;
    if (prayerVisible()) renderPrayers();
    await ensureFor(region, days.filter(key => key.slice(0, 7) !== day.slice(0, 7)), force);
    if (run !== prayerRun) return;
    const events = [], now = Date.now();
    if (alerts) {
      for (let i = 0; i < 30; i++) {
        const source = plusDays(day, i);
        for (const name of names) {
          const setting = preference(all, name), target = prayerTime(region, source, name, all);
          if (!target) continue;
          const body = region.name + ' · ' + timeString(target);
          function event(at, kind, title, early) {
            if (at <= now) return;
            events.push({id:[region.id,source,name,early ? 'early' : 'time'].join('/'), at, kind, title, body,
              sound: kind === 'chime' || kind === 'alarm'});
          }
          if (setting.reminder) event(target - setting.reminder * minute, 'silent', name + 'ga ' + setting.reminder + ' daqiqa qoldi', true);
          if (setting.signal !== 'off') event(target, setting.signal, name === 'Quyosh' ? 'Quyosh chiqish vaqti' : name + ' vaqti', false);
        }
      }
    }
    events.sort((a,b) => a.at - b.at || a.id.localeCompare(b.id));
    coverage = events.slice(0,200);
    App.notifyPlan('namoz', coverage);
    updatePrayerWidget(region, days.slice(0,30), all);
    if (prayerVisible()) renderPrayers();
  }
  function updatePrayerWidget(region, days, all) {
    const now = Date.now(), byDay = new Map(), upcoming = [], boundaries = new Set();
    const horizon = midnight(plusDays(days[days.length - 1],1));
    for (const day of days) {
      const schedule = [];
      if (midnight(day) > now) boundaries.add(midnight(day));
      for (const name of names) {
        const at = prayerTime(region,day,name,all);
        if (at == null) continue;
        const row = {name,time:timeString(at),at};
        schedule.push(row);
        if (name !== 'Quyosh' && at > now && at < horizon) {
          upcoming.push(Object.assign({day},row));
          boundaries.add(at);
        }
      }
      byDay.set(day,schedule.sort((a,b) => a.at - b.at));
    }
    boundaries.add(horizon);
    upcoming.sort((a,b) => a.at - b.at);
    let start = now, index = 0;
    const timeline = [];
    for (const until of [...boundaries].sort((a,b) => a - b)) {
      if (until <= start) continue;
      const shownDay = dayKey(start), schedule = byDay.get(shownDay) || [];
      while (index < upcoming.length && upcoming[index].at <= start) index++;
      const next = upcoming[index];
      const entry = {until,region:region.name,schedule, title:'Namoz vaqtlari',body:'Jadvalni yuklash uchun Namoz bo‘limini oching.'};
      if (next && next.day <= plusDays(shownDay,2)) {
        Object.assign(entry,next,{title:next.name + ' · ' + next.time,
          body:(next.day > shownDay ? dateLabel(next.day,false) + ' · ' : '') + region.name});
      }
      timeline.push(entry);
      start = until;
    }
    const first = timeline[0];
    App.widget('namoz',first ? first.title : 'Namoz vaqtlari',first ? first.body : region.name);
    if (App.widgetTimeline) App.widgetTimeline('namoz',timeline);
  }
  function renderPrayers() {
    const top = prayerVisible() ? byId('main').scrollTop : 0;
    prayerScreen = 'home';
    const region = selectedRegion(), now = Date.now(), day = dayKey(now), all = prefs();
    const times = region && getMonth(region.slug, day.slice(0,7)).rows[day];
    const failed = region && failedAt.has(storeKey(region.slug, day.slice(0,7)));
    let body = '<div id="pr-home"></div><button id="pr-region" class="pr-region card">' + icon('location',20) +
      '<span>Hudud</span><strong>' + esc(region ? region.name : 'Tanlash') + '</strong>' + icon('down',15) + '</button>';
    if (times) {
      const next = futurePrayers(region, day, all, now)[0];
      if (next) body += '<div class="pr-hero"><span>Keyingi namoz' + (next.day !== day ? ' · Ertaga' : '') +
        '</span><div><b>' + timeString(next.at) + '</b><strong>' + next.name + '</strong></div><span class="pr-count">' + icon('clock',15) + remaining(next.at, now) + '</span></div>';
      else body += '<div class="card">Ertangi jadval kutilmoqda. ' + action('pr-retry','Qayta urinish') + '</div>';
      body += '<div class="pr-heading"><h2>Bugungi jadval</h2><span class="muted">' + numericDate(day) + '</span></div><div class="card pr-list pr-prayers">' +
        names.map((name,i) => {
          const p = preference(all, name);
          return '<button class="pr-item" data-prayer="' + i + '"><span class="pr-icon" aria-hidden="true">' + lineIcon(iconPaths[i]) + '</span><span>' +
            name + '</span><strong>' + ((p.signal !== 'off' || p.reminder) ? '<small aria-label="Signal yoqilgan">' + icon('bell',13) + '</small>' : '') +
            timeString(prayerTime(region, day, name, all)) + '</strong>' + icon('chevron',13) + '</button>';
        }).join('') + '</div><div class="pr-foot"><a href="https://namoz-vaqti.uz/">Manba · namoz-vaqti.uz</a><span>' + icon('verify',14) +
        (getMonth(region.slug,day.slice(0,7)).saved ? 'Jadval internetsiz ham ochiladi.' : 'Jadvalni telefonga saqlab bo‘lmadi.') + '</span></div>';
    } else {
      body += '<div class="card pr-message">' + (failed ? 'Bu hudud va sana uchun jadval telefonda saqlanmagan. Yuklash uchun internetga ulanib, qayta urining.' : 'Jadval yuklanmoqda…') +
        (failed ? action('pr-retry','Qayta urinish') : '') + '</div>';
    }
    if (coverage.length) {
      const end = coverage[coverage.length-1].at;
      body += '<div class="card pr-foot">Oxirgi rejalashtirilgan signal · ' + numericDate(dayKey(end)) + ' ' + timeString(end) +
        '<br>Keyingi kunlar uchun ilovani vaqti-vaqti bilan oching.</div>';
    }
    page('Namoz', body);
    if (top) byId('main').scrollTop = top;
    on('pr-region','click', () => showRegions());
    on('pr-retry','click', () => syncPrayers(true));
    document.querySelectorAll('[data-prayer]').forEach(el => el.onclick = () => showPrayerOptions(names[Number(el.dataset.prayer)]));
  }
  async function showPrayerHome() {
    renderPrayers(); syncPrayers();
    clearInterval(prayerTimer);
    let displayed = today(), lastMinute = Math.floor(Date.now() / minute);
    prayerTimer = setInterval(() => {
      if (!prayerVisible()) return;
      if (displayed !== today()) { displayed = today(); syncPrayers(); }
      const tick = Math.floor(Date.now() / minute);
      if (lastMinute !== tick) { lastMinute = tick; renderPrayers(); }
    }, 3000);
  }
  function showRegions(groupIndex) {
    prayerScreen = 'regions';
    const group = Number.isInteger(groupIndex) ? catalog[groupIndex] : null;
    const prompt = group ? 'Tuman yoki shahar' : 'Viloyat, tuman yoki shahar';
    page(group ? group.name : 'Hududni tanlang',
      '<div id="pr-choices"></div><label id="pr-search-bar" class="pr-search">' + icon('search',19) +
      '<input id="pr-search" type="search" aria-label="' + prompt + '" placeholder="' + prompt + '"></label>',
      group ? () => showRegions() : showPrayerHome,{kind:group ? 'push' : 'sheet',tabs:false});
    function results() {
      const box = byId('pr-choices');
      function fold(str) { return str.toLowerCase().replace(/['‘’ʻʼ]/g,''); }
      const query = fold(byId('pr-search').value.trim());
      function section(title, rows) {
        return '<h3 class="pr-group-title">' + esc(title) + '</h3><div class="card pr-list pr-group-list">' + rows + '</div>';
      }
      if (group) {
        const matches = group.regions.filter(r => fold(r.name).includes(query));
        box.innerHTML = matches.length ? section('Tuman yoki shahar',regionRows(matches)) : '';
      } else if (!query) {
        box.innerHTML = section('Viloyat yoki shahar',catalog.map((g,i) =>
          '<button class="pr-item" data-group="' + i + '"><span>' + esc(g.name) + '</span>' + icon('chevron',14) + '</button>').join(''));
      } else {
        box.innerHTML = catalog.map(g => {
          const values = g.regions.filter(r => fold(g.name).includes(query) || fold(r.name).includes(query));
          return values.length ? section(g.name,regionRows(values)) : '';
        }).join('');
      }
      if (!box.innerHTML) box.innerHTML = '<div class="card pr-empty"><strong>Hudud topilmadi</strong>' + action('pr-clear','Qidiruvni tozalash') + '</div>';
      on('pr-clear','click',() => { byId('pr-search').value = ''; results(); byId('pr-search').focus(); });
      box.querySelectorAll('[data-group]').forEach(el => el.onclick = () => showRegions(Number(el.dataset.group)));
      bindRegionRows();
    }
    results(); on('pr-search','input',results); App.dock('#pr-search-bar');
  }
  function regionRows(values) {
    const current = selectedRegion();
    return values.map(r => '<button class="pr-item" data-region-index="' + regions.indexOf(r) + '"><span>' + esc(r.name) +
      '</span>' + (current && r.id === current.id ? icon('check',19) : '') + '</button>').join('');
  }
  function bindRegionRows() {
    document.querySelectorAll('[data-region-index]').forEach(el => el.onclick = () => {
      App.set('namoz.region',regions[Number(el.dataset.regionIndex)].id);
      coverage = []; showPrayerHome(); syncReminders(); document.dispatchEvent(new Event('prayerchange'));
    });
  }
  function showPrayerOptions(name) {
    prayerScreen = 'prayer';
    const original = preference(prefs(),name), region = selectedRegion(), day = today();
    const raw = region && getMonth(region.slug, day.slice(0,7)).rows[day];
    if (!raw) { showPrayerHome(); return; }
    const clock = raw[names.indexOf(name)], base = midnight(day) + inMinutes(clock) * minute;
    const draft = Object.assign({},original);
    const leads = [0,5,10,15,30].map(n => [n,n ? n + ' daqiqa oldin' : 'O‘chiq']);
    function menu(id,title,values,current,set) {
      const button = byId(id);
      button.innerHTML = '<span>' + esc(title) + '</span><strong>' + esc(values.find(v => v[0] === current)[1]) + '</strong>' + icon('adjust',12);
      button.onclick = () => pickerMenu(button,values,current,val => { set(val); preview(); });
    }
    function commit() {
      App.set(prefsKey,Object.assign({},prefs(),{[name]:draft}));
      if (draft.signal === 'alarm') checkPermissionForAlarm();
      else if ((draft.signal !== 'off' || draft.reminder) && !permission().notifications) requestNotifications();
      showPrayerHome(); syncReminders(); document.dispatchEvent(new Event('prayerchange'));
    }
    page(name + ' sozlamalari','<div class="card pr-list"><div class="pr-adjust-card"><span>' + esc(name) + ' vaqti</span>' +
      '<b class="pr-big" id="pr-adjusted"></b><small class="muted" id="pr-original">Jadval bo‘yicha ' + clock + '</small></div>' +
      '<div class="pr-pair"><span>Vaqtni surish</span><span class="pr-tail" id="pr-delta"></span>' + stepper('pr-offset','Vaqtni surish') + '</div></div>' +
      '<div class="card pr-list"><button class="pr-item pr-option" id="pr-advance" aria-label="Oldindan eslatish"></button>' +
      '<div class="pr-early" id="pr-early"></div><button class="pr-item pr-option" id="pr-signal" aria-label="Namoz vaqtidagi signal"></button>' +
      '<button class="pr-item pr-action" id="pr-play">' + icon('play',20) + 'Ovozni tinglash</button></div><div id="pr-permission"></div>',
      showPrayerHome,{actions:[saveAction('Saqlash',commit)]});
    function preview() {
      byId('pr-adjusted').textContent = timeString(base + draft.offset * minute);
      byId('pr-original').hidden = !draft.offset;
      byId('pr-delta').textContent = (draft.offset > 0 ? '+' : '') + draft.offset + ' daq';
      byId('pr-offset-less').disabled = draft.offset <= -30; byId('pr-offset-more').disabled = draft.offset >= 30;
      byId('pr-early').hidden = !draft.reminder;
      byId('pr-early').innerHTML = draft.reminder ? icon('bell',19) + 'Eslatma ' +
        timeString(base + (draft.offset - draft.reminder) * minute) + ' da keladi.' : '';
      byId('pr-play').hidden = draft.signal !== 'chime';
      menu('pr-advance','Oldindan eslatish',leads,draft.reminder,v => draft.reminder = v);
      menu('pr-signal','Namoz vaqtidagi signal',signals,draft.signal,v => draft.signal = v);
      const perm = permission(), needs = (draft.signal !== 'off' || draft.reminder) && (!perm.notifications || (draft.signal === 'alarm' && !perm.exact));
      byId('pr-permission').innerHTML = needs ? action('pr-allow',!perm.notifications ? 'Bildirishnomalarga ruxsat berish' : 'Aniq signalga ruxsat berish') : '';
      on('pr-allow','click',checkPermissionForAlarm);
    }
    on('pr-offset-less','click',() => { draft.offset--; preview(); });
    on('pr-offset-more','click',() => { draft.offset++; preview(); });
    on('pr-play','click',() => { const a = new Audio('prayer-chime.wav'); a.play().catch(() => App.toast('Ovozni ochib bo‘lmadi.')); });
    preview();
  }

  const reminderKey = 'eslatmalar.personal.v1';
  function reminderState() {
    const state = App.get(reminderKey, {items: [], notificationsEnabled: true, soundEnabled: true});
    state.lists ??= [];
    return state;
  }
  const clone = value => JSON.parse(JSON.stringify(value));
  function newReminder(day = today()) {
    const now = Date.now();
    const bytes = new Uint8Array(16);
    crypto.getRandomValues(bytes);
    return {id: Array.from(bytes, b => b.toString(16).padStart(2,'0')).join(''), title: '', note: '',
      day, time: timeString(Math.min(now + 60 * minute, midnight(plusDays(today(),1)) - minute)),
      kind: 'fixed', prayer: 'Shom', offset: 20, rule: 'once', weekdays: [weekday(day)], dates: [day]};
  }
  function occurs(item, day) {
    if (item.rule === 'dates') return item.dates.includes(day);
    if (day < item.day) return false;
    if (item.rule === 'daily') return true;
    if (item.rule === 'weekly') return weekday(day) === weekday(item.day);
    if (item.rule === 'weekdays') return item.weekdays.includes(weekday(day));
    return day === item.day;
  }
  function timingLabel(item) {
    if (item.kind === 'fixed') return item.time;
    return item.offset === 0 ? item.prayer + ' vaqtida' :
      item.prayer + 'dan ' + Math.abs(item.offset) + ' daqiqa ' + (item.offset < 0 ? 'oldin' : 'keyin');
  }
  function selectedWeekdays(item) { return item.rule === 'weekly' ? [weekday(item.day)] : item.weekdays; }
  function relativeDay(day) {
    return day === today() ? 'Bugun' : day === plusDays(today(),1) ? 'Ertaga' : dateLabel(day,day.slice(0,4) !== today().slice(0,4));
  }
  function whenLabel(item) {
    if (item.rule === 'once') return relativeDay(item.day);
    if (item.rule === 'daily') return 'Har kuni';
    if (item.rule === 'dates') return item.dates.length + ' ta sana';
    const selected = selectedWeekdays(item);
    return selected.length === 7 ? 'Har kuni' : selected.length === 1 ? 'Har ' + weekdayNames[selected[0]] : 'Haftada ' + selected.length + ' kun';
  }
  function repeatLabel(item) {
    if (item.rule === 'weekdays') return weekdays.filter(v => item.weekdays.includes(v[0])).map(v => v[1]).join(', ');
    if (item.rule === 'dates') return 'Ko‘p marta · ' + item.dates.length + ' kun';
    return {once:'Bir marta',weekly:'Har hafta',daily:'Har kuni'}[item.rule] || whenLabel(item);
  }
  function scheduleNote(item) {
    if (item.rule === 'dates') {
      const byMonth = new Map(), includeYear = item.dates.some(d => d.slice(0,4) !== today().slice(0,4));
      for (const day of [...item.dates].sort()) {
        const key = day.slice(0,7);
        if (!byMonth.has(key)) byMonth.set(key,[]);
        byMonth.get(key).push(Number(day.slice(8)));
      }
      return [...byMonth].map(([key,days]) => days.join(', ') + '-' + months[Number(key.slice(5,7))-1] + (includeYear ? ' ' + key.slice(0,4) : '')).join(', ');
    }
    if (item.rule === 'once') return dateLabel(item.day,false) + ' · Bir marta';
    if (item.rule === 'daily') return item.day === today() ? 'Bugundan boshlab' : item.day + ' dan boshlab';
    const selected = selectedWeekdays(item);
    return weekdays.filter(v => selected.includes(v[0])).map(v => v[1]).join(', ') + (selected.length === 1 ? ' kuni' : ' kunlari');
  }
  function dayBrowserTitle(day) {
    const name = weekdayNames[weekday(day)];
    return day === today() ? 'Bugun, ' + dateLabel(day,false) : name.charAt(0).toUpperCase() + name.slice(1) + ', ' + dateLabel(day);
  }
  function reminderDue(item, day, region, all) {
    if (item.kind === 'fixed') return midnight(day) + inMinutes(item.time) * minute;
    const prayer = prayerTime(region, day, item.prayer, all);
    return prayer == null ? null : prayer + item.offset * minute;
  }
  function eventFor(item, day, at) { return {id: item.id + '.' + day, item, day, at}; }
  const chronological = (a,b) => a.at - b.at || a.id.localeCompare(b.id);
  function daySchedule(state, day, region, all) {
    const events = [], unresolved = [];
    for (const item of state.items) {
      let waiting = false;
      for (let shift = -1; shift <= 1; shift++) {
        const source = plusDays(day, shift);
        if (!occurs(item, source)) continue;
        const at = reminderDue(item, source, region, all);
        if (at == null) {
          const adjustment = preference(all,item.prayer).offset + item.offset;
          if (!shift || (shift < 0 && adjustment > 0) || (shift > 0 && adjustment < 0)) waiting = true;
        } else if (dayKey(at) === day) { events.push(eventFor(item,source,at)); }
      }
      if (waiting) unresolved.push(item);
    }
    return {events: events.sort(chronological), unresolved};
  }
  function candidateDays(item, day) {
    if (item.rule === 'once') return [item.day];
    if (item.rule === 'dates') return item.dates;
    const history = plusDays(day,-14), start = item.day > history ? item.day : history;
    const end = plusDays(item.day > day ? item.day : day,60);
    const count = (midnight(end) - midnight(start)) / dayMs + 1;
    return Array.from({length: count}, (_,i) => plusDays(start,i - 1)).filter(key => occurs(item,key));
  }

  let remindRun = 0, reminderScreen = '', browsing = '', reminderTimer = 0, scheduledEnd = null, missingPrayer = false;
  function reminderHomeVisible() {
    return App.active === 'eslatmalar' && reminderScreen === 'list' && !!byId('rem-list');
  }
  function plansFor(region, all, candidates) {
    const result = [];
    for (const [item,days] of candidates) for (const day of days) {
      const at = reminderDue(item,day,region,all);
      if (at != null) result.push(eventFor(item,day,at));
    }
    result.sort(chronological);
    return result;
  }
  function publishReminders(state, events) {
    const now = Date.now(), future = events.filter(e => e.at > now);
    const delivery = state.notificationsEnabled ? future.slice(0, 20).map(e => ({
      id: e.id, at: e.at, title: e.item.title, body: e.item.note || timingLabel(e.item), sound: state.soundEnabled
    })) : [];
    scheduledEnd = delivery.length ? delivery[delivery.length-1].at : null;
    App.notifyPlan('eslatmalar',delivery);
    const newestFirst = (a,b) => b.at - a.at || a.id.localeCompare(b.id);
    const asWidget = e => ({id:e.id,title:e.item.title,note:Array.from(e.item.note).slice(0,200).join(''),at:e.at});
    let recent = events.filter(e => e.at <= now).sort(newestFirst).slice(0,4).map(asWidget);
    const timeline = [];
    function snapshot(until) {
      const last = recent[0];
      timeline.push({until,items:recent,title:last ? last.title : 'Eslatmalar',
        body:last ? dateLabel(dayKey(last.at),false) + ' · ' + timeString(last.at) : 'Vaqti o‘tgan eslatma yo‘q'});
    }
    const changes = future.slice(0,512);
    let index = 0;
    while (index < changes.length) {
      const at = changes[index].at, simultaneous = [];
      snapshot(at);
      while (index < changes.length && changes[index].at === at) simultaneous.push(asWidget(changes[index++]));
      recent = simultaneous.concat(recent).sort(newestFirst).slice(0,4);
    }
    snapshot(Number.MAX_SAFE_INTEGER);
    App.widget('eslatmalar',timeline[0].title,timeline[0].body);
    if (App.widgetTimeline) App.widgetTimeline('eslatmalar', timeline);
  }
  async function syncReminders(force = false) {
    const run = ++remindRun;
    if (!App.enabled('eslatmalar')) { scheduledEnd = null; App.notifyPlan('eslatmalar',[]); return; }
    await loadRegions();
    if (run !== remindRun) return;
    const state = reminderState(), region = selectedRegion(), all = prefs(), nowDay = today();
    const candidates = state.items.map(item => [item, candidateDays(item,nowDay)]);
    const prayerDays = new Set();
    for (const [item,days] of candidates) if (item.kind === 'prayer') {
      for (const key of days) prayerDays.add(key);
      const shown = browsing || nowDay;
      for (const shift of [-1,0,1]) {
        const key = plusDays(shown,shift);
        if (occurs(item,key)) prayerDays.add(key);
      }
    }
    // Fixed-time reminders work immediately even when the timetable service is offline.
    publishReminders(state,plansFor(region,all,candidates));
    if (prayerDays.size) {
      await ensureFor(region,[...prayerDays],force);
      if (run !== remindRun) return;
      missingPrayer = !region || [...prayerDays].some(key => !getMonth(region.slug,key.slice(0,7)).rows[key]);
      publishReminders(state,plansFor(region,all,candidates));
    } else { missingPrayer = false; }
    if (reminderHomeVisible()) renderReminders();
  }
  function writeState(next) {
    try { App.set(reminderKey,next); return true; }
    catch (_) { App.toast('Eslatmalarni telefonga saqlab bo‘lmadi.'); return false; }
  }
  let listsVisible = false, calendarMonth = '';
  const progress = list => list.products.filter(p => p.isChecked).length + '/' + list.products.length + ' olindi';
  function listCard(list, subtitle = progress(list)) {
    return '<button class="card rem-link" data-list="' + esc(list.id) + '">' + icon('checklist') +
      '<span class="pr-info"><b>' + esc(list.name) + '</b><span>' + esc(subtitle) + '</span></span>' + icon('chevron',13) + '</button>';
  }
  function bindLists(back) {
    document.querySelectorAll('[data-list]').forEach(el => el.onclick = () => showChecklist(el.dataset.list,back));
  }
  function renderReminders() {
    const top = reminderHomeVisible() ? byId('main').scrollTop : 0;
    reminderScreen = 'list';
    const state = reminderState(), day = browsing || today();
    const region = selectedRegion(), all = prefs();
    const status = (symbol,text) => '<p class="rem-message">' + icon(symbol,16) + esc(text) + '</p>';
    let html = segmented('rem-list',[['calendar','Kalendar'],['lists','Ro‘yxatlar']],listsVisible ? 'lists' : 'calendar');
    if (listsVisible) {
      html += state.lists.length ? state.lists.map(list => listCard(list)).join('') : status('checklist','Hozircha ro‘yxatlar yo‘q');
    } else {
      const {events, unresolved} = daySchedule(state,day,region,all);
      html += '<div id="rem-month" class="card pr-calendar"></div><h3>' + dayBrowserTitle(day) + '</h3>';
      if (!events.length && !unresolved.length) html += status('bell','Bu kun uchun eslatmalar yo‘q');
      if (events.length) html += '<div class="card pr-list">' + events.map(e => {
        const list = state.lists.find(l => l.id === e.item.id);
        const description = '<span>' + esc(list ? progress(list) : whenLabel(e.item)) + '</span>' +
          (list ? '' : '<small>' + esc(scheduleNote(e.item)) + '</small>');
        return '<button class="pr-item rem-event" data-rem-id="' + esc(e.id) + '"><b class="pr-time">' + timeString(e.at) +
          '</b><span class="pr-rule"></span><span class="pr-info"><b>' + esc(e.item.title) + '</b>' + description +
          '</span>' + icon('chevron',13) + '</button>';
      }).join('') + '</div>';
      if (unresolved.length) html += '<h3>Namoz jadvali kutilmoqda</h3><div class="card pr-list">' +
        unresolved.map(item => '<button class="pr-item pr-action" data-rem-edit="' + esc(item.id) + '">' + esc(item.title) + '</button>').join('') + '</div>';
      if (state.items.length && state.notificationsEnabled && !permission().notifications) {
        html += '<div class="card pr-message">Xabar olish uchun bildirishnomalarga ruxsat bering.' + action('rem-perm','Bildirishnoma sozlamalari') + '</div>';
      }
      if (missingPrayer && state.items.some(item => item.kind === 'prayer')) {
        html += '<div class="card pr-message">Ayrim sanalar uchun namoz jadvali yuklanmagan.' + action('rem-retry','Qayta urinish') + '</div>';
      }
    }
    html += '<button id="rem-add" class="primary pr-add">' + icon('plus',17) + (listsVisible ? 'Ro‘yxat yaratish' : 'Eslatma qo‘shish') + '</button>';
    page('Eslatmalar',html,undefined,{actions:[
      {icon:'search',label:'Qidiruv',run:() => searchReminders()},
      {icon:'sliders',label:'Eslatma sozlamalari',run:reminderSettings}
    ]});
    byId('rem-list').onclick = e => {
      const segment = e.target.closest('button');
      if (!segment || segment.getAttribute('aria-pressed') === 'true') return;
      listsVisible = segment.dataset.value === 'lists';
      byId('main').scrollTop = 0;
      renderReminders();
    };
    if (!listsVisible) {
      calendarView(byId('rem-month'),day,key => {
        const schedule = daySchedule(state,key,region,all);
        return schedule.events.length || schedule.unresolved.length;
      },key => {
        browsing = key === today() ? '' : key;
        calendarMonth = '';
        renderReminders(); syncReminders();
      },true);
    }
    bindLists(renderReminders);
    on('rem-perm','click',reminderSettings);
    on('rem-retry','click',() => syncReminders(true));
    on('rem-add','click',() => editReminder(null,renderReminders,listsVisible ? {name:'',products:[]} : null));
    App.dock('#rem-add');
    if (top) byId('main').scrollTop = top;
    document.querySelectorAll('[data-rem-id]').forEach(el => el.onclick = () => reminderDetail(el.dataset.remId));
    document.querySelectorAll('[data-rem-edit]').forEach(el => el.onclick = () => {
      const id = el.dataset.remEdit;
      if (state.lists.some(l => l.id === id)) showChecklist(id,renderReminders);
      else editReminder(id,renderReminders);
    });
  }
  function showReminders() {
    browsing = ''; calendarMonth = ''; listsVisible = false;
    renderReminders(); syncReminders(); clearInterval(reminderTimer);
    let lastMinute = Math.floor(Date.now() / minute), lastDay = today();
    reminderTimer = setInterval(() => {
      if (!reminderHomeVisible()) return;
      if (lastDay !== today()) {
        lastDay = today();
        if (!browsing) calendarMonth = '';
        syncReminders();
      }
      const tick = Math.floor(Date.now() / minute);
      if (tick !== lastMinute) { lastMinute = tick; renderReminders(); }
    },3000);
  }
  function reminderSettings() {
    reminderScreen = 'settings';
    const state = reminderState(), perm = permission();
    page('Eslatma sozlamalari','<div class="card pr-list"><label class="pr-check pr-pair">Bildirishnomalar<input type="checkbox" id="rem-notify"' +
      (state.notificationsEnabled ? ' checked' : '') + '></label><label class="pr-check pr-pair">Bildirishnoma ovozi<input type="checkbox" id="rem-sound"' +
      (state.soundEnabled ? ' checked' : '') + '></label></div>' +
      (!perm.notifications ? '<div class="pr-foot pr-margins">Bildirishnomalarga ruxsat berilmagan.' + action('rem-allow','Ruxsat berish') +
        action('rem-system','Android sozlamalarini ochish') + '</div>' : '') +
      (scheduledEnd && state.notificationsEnabled ? '<p class="pr-foot pr-margins">Eslatmalar ' + dateLabel(dayKey(scheduledEnd),false) + ', soat ' + timeString(scheduledEnd) +
      ' gacha rejalashtirilgan.</p>' : ''),renderReminders,{actions:[saveAction('Saqlash',save)]});
    const notify = byId('rem-notify'), sound = byId('rem-sound');
    notify.onchange = () => { sound.disabled = !notify.checked; }; notify.onchange();
    on('rem-allow','click',requestNotifications);
    on('rem-system','click',() => { if (App.notificationSettings) App.notificationSettings(); });
    function save() {
      const next = reminderState(); next.notificationsEnabled = notify.checked; next.soundEnabled = sound.checked;
      if (writeState(next)) {
        if (notify.checked && !permission().notifications) requestNotifications();
        renderReminders(); syncReminders();
      }
    }
  }
  function findOccurrence(id) {
    const dot = id.lastIndexOf('.'), source = id.slice(dot + 1);
    const item = reminderState().items.find(value => value.id === id.slice(0,dot));
    if (!item || !validDay(source) || !occurs(item,source)) return null;
    return eventFor(item,source,reminderDue(item,source,selectedRegion(),prefs()));
  }
  function reminderDetail(id) {
    const e = findOccurrence(id);
    if (!e) { renderReminders(); return; }
    if (reminderState().lists.some(l => l.id === e.item.id)) { showChecklist(e.item.id,renderReminders); return; }
    reminderScreen = 'detail';
    page('Eslatma','<div class="card pr-detail"><h2>' + esc(e.item.title) + '</h2>' +
      (e.item.note ? '<p class="pr-note">' + esc(e.item.note) + '</p>' : '') + '</div><h3 class="pr-group-title">Jadval</h3><div class="card pr-list">' +
      row('Sana',relativeDay(e.at == null ? e.day : dayKey(e.at))) + row('Vaqt',e.at == null ? 'Jadval kutilmoqda' : timeString(e.at)) +
      (e.item.kind === 'prayer' ? row('Namozga nisbatan',timingLabel(e.item)) : '') +
      row('Takrorlanishi',repeatLabel(e.item)) +
      (e.item.rule === 'dates' ? '<div class="pr-pair">' + esc(scheduleNote(e.item)) + '</div>' : '') + '</div>' +
      '<div class="card pr-list"><button class="pr-item pr-action" id="rem-edit">' + icon('pencil',18) + 'Tahrirlash</button>' +
      '<button class="pr-item pr-danger" id="rem-delete">' + icon('trash',18) + 'O‘chirish</button></div>',renderReminders);
    on('rem-edit','click',() => editReminder(e.item.id,() => reminderDetail(id)));
    on('rem-delete','click',() => confirmDelete(e.item));
  }
  function confirmation(title, message, choices) {
    const dlg = document.createElement('dialog');
    dlg.className = 'pr-alert';
    dlg.setAttribute('aria-label',title);
    dlg.innerHTML = '<strong>' + esc(title) + '</strong><p>' + esc(message) + '</p><div>' +
      choices.map((choice,i) => '<button data-choice="' + i + '" class="' + (choice.danger ? 'pr-danger' : '') + '">' + esc(choice.label) + '</button>').join('') + '</div>';
    document.body.appendChild(dlg); dlg.showModal();
    dlg.addEventListener('close',() => dlg.remove(),{once:true});
    dlg.onclick = e => {
      const btn = e.target.closest('button');
      if (btn) { const choice = choices[Number(btn.dataset.choice)]; dlg.close(); if (choice.run) choice.run(); }
    };
  }
  function searchReminders(query = '') {
    reminderScreen = 'search';
    const state = reminderState();
    page('Qidiruv','<label class="pr-search">' + icon('search') +
      '<input id="rem-search" type="search" placeholder="Eslatma, ro‘yxat yoki mahsulot" value="' + esc(query) +
      '"></label><div id="rem-results" class="pr-view"></div>',renderReminders,{kind:'push',tabs:true});
    const input = byId('rem-search'), results = byId('rem-results');
    const back = () => searchReminders(input.value);
    const fold = text => text.toLowerCase().replace(/[‘’ʻʼ`']/g,"'");
    function filter() {
      const term = fold(input.value.trim());
      if (!term) { results.replaceChildren(); return; }
      const matches = text => fold(text || '').includes(term);
      const lists = state.lists.map(list => {
        const match = list.products.find(p => matches(p.name));
        if (!match && !matches(list.name)) return '';
        return listCard(list,match ? match.name + (match.isChecked ? ' · olindi' : ' · olinmagan') : progress(list));
      }).join('');
      const reminders = state.items.filter(item => !state.lists.some(l => l.id === item.id) &&
        (matches(item.title) || matches(item.note))).map(item =>
        '<button class="card rem-link" data-edit="' + esc(item.id) + '"><span class="pr-info"><b>' + esc(item.title) +
        '</b><span>' + esc(whenLabel(item) + ' · ' + timingLabel(item)) + '</span></span></button>').join('');
      results.innerHTML = (lists ? '<h3>Ro‘yxatlar</h3>' + lists : '') +
        (reminders ? '<h3>Eslatmalar</h3>' + reminders : '') || '<p class="muted">Hech narsa topilmadi</p>';
      bindLists(back);
      results.querySelectorAll('[data-edit]').forEach(el => el.onclick = () => editReminder(el.dataset.edit,back));
    }
    input.oninput = filter;
    filter();
    if (!query) input.focus();
  }
  function showChecklist(id,back) {
    const state = reminderState(), list = state.lists.find(l => l.id === id);
    if (!list) { back(); return; }
    reminderScreen = 'checklist';
    const reminder = state.items.find(i => i.id === id);
    const rows = list.products.map((p,i) =>
      '<button class="pr-item rem-product" data-product="' + i + '" aria-pressed="' + p.isChecked + '">' +
      icon(p.isChecked ? 'verify' : 'circle',22) + '<span>' + esc(p.name) + '</span></button>').join('');
    page(list.name,'<p class="pr-foot pr-margins" id="rem-progress">' + progress(list) + '</p><div class="card pr-list">' +
      (rows || '<p class="pr-pair muted">Hozircha mahsulotlar yo‘q</p>') + '</div>' +
      '<div class="card pr-list"><button class="pr-item pr-field-row" id="rem-alarm">' + icon('bell') + 'Eslatma<strong>' +
      (reminder ? esc(whenLabel(reminder) + ' · ' + timingLabel(reminder)) : 'O‘chiq') + '</strong>' + icon('chevron',13) +
      '</button></div><button id="rem-edit" class="primary pr-add">' + icon('pencil',18) + 'Ro‘yxatni tahrirlash</button>',
      back,{kind:'push',tabs:true});
    document.querySelectorAll('[data-product]').forEach(el => el.onclick = () => {
      const next = reminderState(), current = next.lists.find(l => l.id === id);
      const product = current.products[Number(el.dataset.product)];
      product.isChecked = !product.isChecked;
      if (!writeState(next)) return;
      el.setAttribute('aria-pressed',String(product.isChecked));
      el.querySelector('svg').outerHTML = icon(product.isChecked ? 'verify' : 'circle',22);
      byId('rem-progress').textContent = progress(current);
    });
    function edit() { editReminder(id,() => showChecklist(id,back),reminderState().lists.find(l => l.id === id)); }
    on('rem-alarm','click',edit); on('rem-edit','click',edit); App.dock('#rem-edit');
  }
  function confirmDelete(item, isList = false) {
    confirmation(isList ? 'Ro‘yxat o‘chirilsinmi?' : 'Eslatma o‘chirilsinmi?',
      isList ? 'Ro‘yxat, bandlari va unga bog‘langan eslatma o‘chadi.' : 'Eslatma va uning kelgusi takrorlanishlari o‘chadi.', [
      {label:'Bekor qilish'}, {label:'O‘chirish',danger:true,run:() => {
        const next = reminderState(); next.items = next.items.filter(i => i.id !== item.id);
        if (isList) next.lists = next.lists.filter(l => l.id !== item.id);
        if (writeState(next)) { renderReminders(); syncReminders(); }
      }}
    ]);
  }
  function editReminder(id,back,list = null) {
    const old = reminderState().items.find(i => i.id === id);
    const draft = old ? clone(old) : newReminder(!list && browsing ? browsing : today());
    const products = list ? clone(list.products) : [];
    let focusTitle = !id, scheduled = !list || !!old;
    if (list) {
      draft.title = list.name;
      if (id) draft.id = id;
      if (!products.length) products.push({name:'',isChecked:false});
    }
    function editProducts() {
      const box = byId('rem-products');
      function draw(focus) {
        box.innerHTML = products.map((p,i) => '<div class="pr-pair"><input aria-label="Mahsulot nomi" placeholder="Mahsulot nomi" ' +
          'maxlength="120" enterkeyhint="next" value="' + esc(p.name) + '"><button aria-label="Mahsulotni olib tashlash" class="pr-remove" data-remove="' +
          i + '">' + icon('minusCircle') + '</button></div>').join('') +
          '<button class="pr-item pr-action" id="rem-product-add">' + icon('plus') + 'Mahsulot qo‘shish</button>';
        const fields = box.querySelectorAll('input');
        fields.forEach((field,i) => {
          field.oninput = () => { products[i].name = field.value; };
          field.onkeydown = e => {
            if (e.key !== 'Enter' || e.isComposing) return;
            e.preventDefault();
            if (fields[i+1]) fields[i+1].focus(); else append();
          };
        });
        function append() {
          const empty = products.findIndex(p => !p.name.trim());
          if (empty >= 0) { fields[empty].focus(); return; }
          products.push({name:'',isChecked:false}); draw(products.length-1);
        }
        box.querySelectorAll('[data-remove]').forEach(el => el.onclick = () => {
          products.splice(Number(el.dataset.remove),1); draw();
        });
        byId('rem-product-add').onclick = append;
        if (focus != null) fields[focus]?.focus();
      }
      draw();
    }
    function editor() {
      reminderScreen = 'editor';
      const placeholder = list ? 'Ro‘yxat nomi' : 'Eslatma nomi';
      function chrome() { return {kind:'sheet',actions:[saveAction(list && !id ? 'Yaratish' : 'Saqlash',submit,!draft.title.trim())]}; }
      page(id ? 'Tahrirlash' : list ? 'Yangi ro‘yxat' : 'Yangi eslatma','<div class="card pr-list pr-inputs">' +
        '<input id="rem-title" aria-label="' + placeholder + '" placeholder="' + placeholder + '" maxlength="120" required value="' + esc(draft.title) + '">' +
        (list ? '</div><h3 class="pr-group-title">Mahsulotlar</h3><div class="card pr-list" id="rem-products"></div>' +
          '<div class="card pr-list"><label class="pr-check">' + icon('bell') + 'Eslatma<input type="checkbox" role="switch" id="rem-schedule"' +
          (scheduled ? ' checked' : '') + '></label></div>' :
          '<textarea id="rem-note" aria-label="Izoh (ixtiyoriy)" placeholder="Izoh (ixtiyoriy)" maxlength="1000" rows="1">' + esc(draft.note) + '</textarea></div>') +
        '<div id="rem-plan" class="pr-view"' + (scheduled ? '' : ' hidden') + '><h3 class="pr-group-title">Jadval</h3><div class="card pr-list"><button class="pr-item pr-field-row" id="rem-when">' +
        icon('calendar') + '<span>Qachon</span><span class="pr-info pr-end"><span>' + esc(whenLabel(draft)) + '</span><small>' +
        esc(scheduleNote(draft)) + '</small></span>' + icon('chevron',13) + '</button><button class="pr-item pr-field-row" id="rem-time">' +
        icon('clock') + '<span>Vaqt</span><strong>' + esc(timingLabel(draft)) + '</strong>' + icon('chevron',13) +
        '</button></div><p class="pr-foot pr-margins">Toshkent vaqti bilan.</p></div>' +
        (id ? '<div class="card pr-list">' + action('rem-remove',list ? 'Ro‘yxatni o‘chirish' : 'Eslatmani o‘chirish','pr-item pr-danger') + '</div>' : ''),back,chrome());
      const name = byId('rem-title'), note = byId('rem-note');
      name.oninput = () => {
        const enabled = !!draft.title.trim();
        draft.title = name.value;
        if (enabled !== !!draft.title.trim()) App.chrome(chrome());
      };
      if (list) {
        editProducts();
        on('rem-schedule','change',e => { scheduled = e.target.checked; byId('rem-plan').hidden = !scheduled; });
      } else {
        note.oninput = () => {
          draft.note = note.value;
          note.style.height = 'auto'; note.style.height = Math.min(120,Math.max(44,note.scrollHeight)) + 'px';
        };
        note.oninput();
      }
      name.onkeydown = e => {
        if (e.key === 'Enter' && !e.isComposing) {
          e.preventDefault();
          (note || document.querySelector('#rem-products input') || byId('rem-product-add')).focus();
        }
      };
      if (focusTitle) { focusTitle = false; name.focus({preventScroll:true}); }
      on('rem-when','click',() => pickWhen(draft,editor));
      on('rem-time','click',() => pickTime(draft,editor));
      on('rem-remove','click',() => confirmDelete(draft,!!list));
      function submit() {
        if (!draft.title.trim()) return;
        const due = scheduled ? reminderDue(draft,draft.day,selectedRegion(),prefs()) : null;
        if (!old && draft.rule === 'once' && due != null && due <= Date.now()) {
          confirmation('Bu vaqt o‘tgan','Eslatma ertaga shu vaqtga saqlansinmi?',[
            {label:'Ertaga eslatish',run:() => { draft.day = plusDays(today(),1); draft.dates = [draft.day]; commit(); }},
            {label:'Vaqtni o‘zgartirish',run:() => pickTime(draft,editor)}
          ]);
        } else { commit(); }
      }
    }
    function commit() {
      const next = reminderState();
      draft.title = draft.title.trim(); draft.note = draft.note.trim();
      const ix = next.items.findIndex(i => i.id === draft.id);
      if (old && ix < 0) { App.toast('Bu eslatma endi mavjud emas.'); renderReminders(); return; }
      if (list) {
        const saved = {id:draft.id,name:draft.title,products:products.map(p => ({...p,name:p.name.trim()})).filter(p => p.name)};
        if (id) next.lists = next.lists.map(l => l.id === id ? saved : l);
        else next.lists.unshift(saved);
      }
      if (!scheduled) {
        if (ix >= 0) next.items.splice(ix,1);
      } else if (ix < 0) next.items.push(draft);
      else next.items[ix] = draft;
      if (writeState(next)) {
        if (scheduled && next.notificationsEnabled && !permission().notifications) requestNotifications();
        if (list && !id) showChecklist(draft.id,renderReminders);
        else if (list) back();
        else renderReminders();
        syncReminders();
      }
    }
    editor();
  }
  function calendarView(box, initial, marked, select, inline = false) {
    let month = (inline && calendarMonth) || initial.slice(0,7) + '-01';
    function shift(n) { return dayKey(Date.UTC(Number(month.slice(0,4)), Number(month.slice(5,7)) - 1 + n,1)); }
    function draw() {
      if (inline) calendarMonth = month;
      const first = (weekday(month) + 6) % 7;
      const following = shift(1), n = Math.round((midnight(following) - midnight(month)) / dayMs);
      const monthName = months[Number(month.slice(5,7)) - 1];
      box.innerHTML = '<div class="pr-cal-title"><button aria-label="Oldingi oy" data-month="-1">' + icon('back',19) +
        '</button><label class="pr-month-label">' + monthName.charAt(0).toUpperCase() + monthName.slice(1) + ' ' + month.slice(0,4) +
        '<input type="month" aria-label="Oy va yil" min="2000-01" max="2100-12" value="' + month.slice(0,7) + '"></label>' +
        '<button aria-label="Keyingi oy" data-month="1">' + icon('chevron',19) + '</button></div><div class="pr-cal-days">' +
        weekdays.map(v => '<small>' + esc(v[1]) + '</small>').join('') + '<span></span>'.repeat(first) +
        Array.from({length:n},(_,i) => {
          const key = plusDays(month,i), hasMark = !!marked(key);
          return '<button data-day="' + key + '" class="' + (key === initial && select ? 'pr-cal-active ' : '') +
            (hasMark ? 'pr-cal-marked' : '') + '" aria-label="' + dateLabel(key) + (inline && hasMark ? ', Eslatma bor' : '') +
            '" aria-pressed="' + (key === initial || (!inline && hasMark)) +
            '"' + (!select ? ' tabindex="-1"' : '') + '>' + (i+1) + '</button>';
        }).join('') + '</div>';
      box.querySelectorAll('[data-month]').forEach(el => {
        const next = shift(Number(el.dataset.month)); el.disabled = !allowedDay(next);
        el.onclick = () => { month = next; draw(); };
      });
      box.querySelector('input').onchange = e => { const key = e.target.value + '-01'; if (allowedDay(key)) { month = key; draw(); } };
      if (select) box.querySelectorAll('[data-day]').forEach(el => el.onclick = () => select(el.dataset.day));
    }
    draw();
  }
  function dayPicker(initial,select,marked = () => false) {
    modal('Sana tanlash','<div class="card pr-calendar"></div>',(dlg,close) => {
      calendarView(dlg.querySelector('.pr-calendar'),initial,marked,day => { close(); select(day); });
    });
  }
  function pickWhen(draft,back) {
    const value = clone(draft);
    const selected = new Set(value.rule === 'dates' ? value.dates : [value.day]);
    const usesWeekdays = ['weekdays','weekly'].includes(value.rule);
    function choice(id,label,detail,active) {
      return '<button id="' + id + '" class="pr-item pr-when-choice' + (active ? ' is-selected' : '') + '">' + icon('calendar',22) +
        '<span class="pr-info"><b>' + label + '</b><small>' + esc(detail) + '</small></span>' + (active ? icon('check',19) : '') + icon('chevron',13) + '</button>';
    }
    function finish() { Object.assign(draft,value); back(); }
    function choices() {
      reminderScreen = 'when';
      modal('Qachon eslatilsin?', '<div class="card pr-list">' +
        choice('rem-dates','Sana tanlash',usesWeekdays ? 'Bitta yoki bir nechta sana' : value.rule === 'once' ? scheduleNote(value) : whenLabel(value), !usesWeekdays) +
        choice('rem-week','Hafta kunlari',usesWeekdays ? scheduleNote(value) : 'Tanlangan kunlarda takrorlanadi',usesWeekdays) + '</div>',(dlg,close) => {
          dlg.querySelector('#rem-dates').onclick = () => { close(); dateEditor(); };
          dlg.querySelector('#rem-week').onclick = () => { close(); weekdayEditor(); };
        },true);
    }
    function backToChoices() { back(); pickWhen(draft,back); }
    function weekdayEditor() {
      const days = new Set(usesWeekdays ? selectedWeekdays(value) : [weekday(today())]);
      function save() {
        if (!days.size) return;
        if (!usesWeekdays) value.day = today();
        value.rule = 'weekdays'; value.weekdays = [...days].sort(); finish();
      }
      const chrome = () => ({kind:'push',tabs:false,actions:[saveAction('Tanlash',save,!days.size)]});
      page('Hafta kunlari','<div class="card pr-list">' + weekdays.map(([n,label]) =>
        '<label class="pr-check pr-pair"><span>' + label + '</span><input type="checkbox" data-weekday="' + n +
        '"' + (days.has(n) ? ' checked' : '') + ' aria-label="' + weekdayNames[n] + '"></label>').join('') + '</div>',backToChoices,chrome());
      document.querySelectorAll('[data-weekday]').forEach(el => el.onchange = () => {
        const n = Number(el.dataset.weekday); if (el.checked) days.add(n); else days.delete(n);
        App.chrome(chrome());
      });
    }
    let daily = value.rule === 'daily';
    function dateEditor() {
      const keys = [...selected].sort(), first = keys[0] || today(), start = draft.rule === 'daily' ? draft.day : today();
      function save() {
        if (daily) { value.day = start; value.rule = 'daily'; }
        else { if (!keys.length) return; value.day = first; value.dates = keys; value.rule = keys.length === 1 ? 'once' : 'dates'; }
        finish();
      }
      page('Sana tanlash','<div class="card pr-list"><label class="pr-check pr-pair">Har kuni<input type="checkbox" id="rem-daily"' +
        (daily ? ' checked' : '') + '></label></div>' + (daily ? '<div class="card pr-calendar" id="rem-calendar"></div><p class="pr-foot">' +
        (start === today() ? 'Bugundan boshlab' : dateLabel(start) + ' dan boshlab') + ' har kuni</p>' :
        '<div class="card pr-list"><button id="rem-add-date" class="pr-item pr-action">' + icon('calendar',20) + 'Sana qo‘shish</button></div>' +
        (keys.length ? '<h3>Tanlangan sanalar (' + keys.length + ')</h3><div class="card pr-list">' + keys.map(key =>
          '<div class="pr-pair"><span>' + dateLabel(key) + '</span><button class="pr-remove" data-remove-date="' + key + '" aria-label="' + dateLabel(key) +
          ' sanasini olib tashlash">' + icon('minusCircle',20) + '</button></div>').join('') + '</div>' : '')),
        backToChoices,{kind:'push',tabs:false,actions:[saveAction('Tanlash',save,!daily && !keys.length)]});
      on('rem-daily','change',e => { daily = e.target.checked; dateEditor(); });
      if (daily) calendarView(byId('rem-calendar'),start > today() ? start : today(),key => key >= start);
      on('rem-add-date','click',() => dayPicker(first,day => { selected.add(day); dateEditor(); },key => selected.has(key)));
      document.querySelectorAll('[data-remove-date]').forEach(el => el.onclick = () => { selected.delete(el.dataset.removeDate); dateEditor(); });
    }
    choices();
  }
  function wheel(box,label,count,initial,choose) {
    const rowHeight = 32;
    box.setAttribute('role','spinbutton'); box.setAttribute('aria-label',label);
    box.setAttribute('aria-valuemin','0'); box.setAttribute('aria-valuemax',String(count-1)); box.tabIndex = 0;
    box.innerHTML = Array.from({length:count},(_,i) => '<div data-number="' + i + '">' + String(i).padStart(2,'0') + '</div>').join('');
    function position(n) {
      const selected = Math.min(count-1,Math.max(0,n));
      box.scrollTop = selected * rowHeight; update();
    }
    function update() {
      const n = Math.min(count-1,Math.max(0,Math.round(box.scrollTop / rowHeight)));
      box.setAttribute('aria-valuenow',String(n));
      [...box.children].forEach((el,i) => {
        const delta = Math.abs(i - n);
        el.style.opacity = delta === 0 ? '1' : delta === 1 ? '.57' : '.26';
      });
      choose(n);
    }
    box.onscroll = update; box.onclick = e => { const item = e.target.closest('[data-number]'); if (item) position(Number(item.dataset.number)); };
    box.onkeydown = e => {
      if (['ArrowDown','ArrowUp','Home','End'].includes(e.key)) {
        e.preventDefault(); const n = Number(box.getAttribute('aria-valuenow'));
        position(e.key === 'Home' ? 0 : e.key === 'End' ? count-1 : n + (e.key === 'ArrowDown' ? 1 : -1));
      }
    };
    position(initial);
  }
  function segmented(id, choices, current) {
    return '<div class="pr-segment" id="' + id + '">' + choices.map(([v,t]) => '<button data-value="' + v + '" aria-pressed="' + (current === v) +
      '" class="' + (current === v ? 'active' : '') + '">' + esc(t) + '</button>').join('') + '</div>';
  }
  function pickTime(draft,back) {
    reminderScreen = 'time';
    const value = clone(draft), region = selectedRegion();
    let before = value.offset < 0;
    function draw() {
      const fixed = value.kind === 'fixed';
      page('Vaqt','<div class="card pr-segment-card">' + segmented('rem-kind',[['fixed','Aniq vaqt'],['prayer','Namozga bog‘lash']],value.kind) +
        '</div>' + (fixed ? '<h3 class="pr-group-title">Toshkent vaqti</h3><div class="card pr-time-card"><div class="pr-wheel-labels"><span>Soat</span>' +
        '<span>Daqiqa</span></div><div class="pr-wheels"><div class="pr-wheel" id="rem-hour"></div><b>:</b><div class="pr-wheel" id="rem-minute"></div></div></div>' :
        '<div class="card pr-list"><button class="pr-item pr-option" id="rem-prayer" aria-label="Namoz"><span>Namoz</span><strong>' +
        esc(value.prayer) + '</strong>' + icon('adjust',12) + '</button></div><p class="pr-foot pr-margins">Namoz vaqtlari ' +
        esc(region ? region.name : 'tanlangan') + ' hududi uchun olinadi.</p><h3 class="pr-group-title">Eslatish vaqti</h3><div class="card pr-list">' +
        '<div class="pr-segment-card">' + segmented('rem-relation',[['before','Oldin'],['after','Keyin']],before ? 'before' : 'after') +
        '</div><div class="pr-pair"><span id="rem-amount">' + Math.abs(value.offset) + ' daqiqa</span>' + stepper('rem-offset','Daqiqa') +
        '</div></div><p class="pr-foot pr-margins" id="rem-preview">' + esc(timingLabel(value)) + '</p>'),
        back,{actions:[saveAction('Tanlash',() => { Object.assign(draft,value); back(); })]});
      byId('rem-kind').onclick = e => { const btn = e.target.closest('button'); if (btn && btn.dataset.value !== value.kind) { value.kind = btn.dataset.value; draw(); } };
      if (fixed) {
        const [h,m] = value.time.split(':').map(Number);
        wheel(byId('rem-hour'),'Soat',24,h,n => { value.time = String(n).padStart(2,'0') + value.time.slice(2); });
        wheel(byId('rem-minute'),'Daqiqa',60,m,n => { value.time = value.time.slice(0,3) + String(n).padStart(2,'0'); });
      } else {
        const button = byId('rem-prayer');
        button.onclick = () => pickerMenu(button,names.filter(x => x !== 'Quyosh' || value.prayer === 'Quyosh').map(x => [x,x]),value.prayer,name => { value.prayer = name; draw(); });
        byId('rem-relation').onclick = e => { const btn = e.target.closest('button'); if (btn) { before = btn.dataset.value === 'before'; value.offset = Math.abs(value.offset)*(before ? -1 : 1); draw(); } };
        function offset(delta) { value.offset = Math.max(0,Math.min(180,Math.abs(value.offset)+delta)) * (before ? -1 : 1); draw(); }
        byId('rem-offset-less').disabled = Math.abs(value.offset) === 0; byId('rem-offset-more').disabled = Math.abs(value.offset) === 180;
        on('rem-offset-less','click',() => offset(-5)); on('rem-offset-more','click',() => offset(5));
      }
    }
    draw();
  }
  App.register('namoz',{
    show: showPrayerHome,
    hide() { clearInterval(prayerTimer); prayerScreen = ''; closeDialogs(); },
    refresh() { if (prayerVisible()) syncPrayers(); },
    sync: syncPrayers,
    async open(id) {
      await loadRegions();
      if (App.active !== 'namoz') return;
      showPrayerHome();
      const parts = String(id || '').split('/');
      if (parts.length === 4 && selectedRegion() && selectedRegion().id === parts[0] && names.includes(parts[2])) {
        showPrayerOptions(parts[2]);
      }
    }
  });
  App.register('eslatmalar',{
    show: showReminders,
    hide() { clearInterval(reminderTimer); reminderScreen = ''; browsing = ''; closeDialogs(); },
    refresh() { if (reminderHomeVisible()) syncReminders(); },
    sync: syncReminders,
    async open(id) {
      await loadRegions();
      if (App.active === 'eslatmalar') {
        showReminders();
        if (id) reminderDetail(String(id));
      }
    }
  });
})();
