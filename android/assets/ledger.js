(() => {
  'use strict';

  const KEY = 'hisob.ledger.v1';
  const MAX = 99_999_999_999_999;
  const MONTHS = ['Yanvar','Fevral','Mart','Aprel','May','Iyun','Iyul','Avgust','Sentabr','Oktabr','Noyabr','Dekabr'];
  const KINDS = { expense: 'Chiqim', income: 'Kirim' };
  const TYPES = { all: 'Barchasi', ordinary: 'Oddiy', planned: 'Rejalashtirilgan', loan: 'Qarz' };
  const LOAN_STATES = { open: 'Ochiq', partial: 'Qisman yopilgan', closed: 'Yopilgan' };
  
  const defaults = [
    ['expense.food','Ovqat'], ['expense.transport','Transport'], ['expense.home','Uy'],
    ['expense.health','Sog‘liq'], ['expense.shopping','Xarid'], ['expense.other','Boshqa'],
    ['income.salary','Oylik'], ['income.extra','Qo‘shimcha daromad'], ['income.gift','Sovg‘a'],
    ['income.other','Boshqa'], ['expense.loan','Qarz'], ['income.loan','Qarz']
  ].map(([id,name]) => ({ id, name, kind:id.split('.')[0], archived:false }));
  const errors = {
    amount:'Summani tekshiring. Kirim va chiqim 0,01 dan 999 999 999 999,99 so‘mgacha bo‘lishi mumkin.',
    date:'Sanani tekshiring.', category:'Kirim yoki chiqimga mos kategoriya tanlang.',
    duplicate:'Kategoriya uchun 1–30 belgidan iborat, shu turda takrorlanmagan nom kiriting.',
    note:'Izoh 300 belgidan oshmasin.', missing:'Yozuv topilmadi. Yozuvlar tarixini qayta oching.',
    loan:'To‘lov qarz qoldig‘idan oshmasligi va sanasi qarz berilgan yoki olingan kundan oldin bo‘lmasligi kerak. Qarzni o‘chirish uchun avval unga tegishli to‘lovlarni o‘chiring.',
    store:'Hisob yozuvlarini ochib bo‘lmadi. Ilovani qayta ochib ko‘ring.'
  };
  const esc = value => App.esc(String(value));
  const pad = n => String(n).padStart(2, '0');
  const clone = value => JSON.parse(JSON.stringify(value));
  const fail = why => { throw new Error(errors[why] || why); };
  const dateKey = date => `${date.getFullYear()}-${pad(date.getMonth()+1)}-${pad(date.getDate())}`;
  const today = () => dateKey(new Date());
  function localDate(day, hour=12) {
    const [y,m,d] = day.split('-').map(Number);
    return new Date(y,m-1,d,hour);
  }
  function validDay(day) {
    return typeof day === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(day) && day >= '1900-01-01' && dateKey(localDate(day)) === day;
  }
  const monthName = month => `${MONTHS[Number(month.slice(5,7))-1]} ${month.slice(0,4)}`;
  const dayName = day => `${day.slice(0,4)}-yil ${Number(day.slice(8))}-${MONTHS[Number(day.slice(5,7))-1].toLowerCase()}`;
  function shiftDay(day, count) { const d=localDate(day); d.setDate(d.getDate()+count); return dateKey(d); }
  function shiftMonth(month, count) { const d=localDate(month+'-01'); d.setMonth(d.getMonth()+count); return dateKey(d).slice(0,7); }
  function monthEnd(month) { const d=localDate(month+'-01'); d.setMonth(d.getMonth()+1,0); return dateKey(d); }
  const characterCount = text => Array.from(text).length;
  const fold = text => text.normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
  function uid() {
    const bytes = crypto.getRandomValues(new Uint8Array(16));
    return Array.from(bytes, b => b.toString(16).padStart(2,'0')).join('');
  }
  function parseMoney(text, signed=false, digits=2) {
    let str=String(text).replace(/[ \u00a0\u202f]/g,'').replace(',','.');
    const negative=/^[-−]/.test(str);
    if (negative && signed) str=str.slice(1);
    const match=/^(\d{1,12})(?:\.(\d*))?$/.exec(str);
    if (!match || (match[2] || '').length > digits) fail('amount');
    const minor=BigInt(match[1]) * (10n ** BigInt(digits)) + BigInt((match[2]||'').padEnd(digits,'0'));
    if (minor > BigInt(MAX) || (!signed && !minor)) fail('amount');
    return Number(negative ? -minor : minor);
  }
  function money(value, digits=2) {
    let n=BigInt(value); const sign=n<0n ? '−' : ''; if (n<0n) n=-n;
    const s=String(n).padStart(digits+1,'0');
    const whole=s.slice(0,-digits).replace(/\B(?=(\d{3})+(?!\d))/g,' ');
    const fraction=s.slice(-digits).replace(/0+$/,'');
    return sign + whole + (fraction ? ','+fraction : '');
  }
  const cash = n => money(n)+' so‘m';
  const signedCash = n => (n>0 ? '+' : '')+cash(n);
  function groupInput(el,signed=false) {
    const text=el.value, raw=text.replace(/[ \u00a0\u202f]/g,'').replace(/\./g,',');
    const match=/^([-−]?)(\d*)(,\d*)?$/.exec(raw);
    if(!match || (match[1] && !signed)) return text;
    const grouped=match[1]+match[2].replace(/\B(?=(\d{3})+(?!\d))/g,' ')+(match[3]||'');
    if(grouped!==text) {
      const logical=text.slice(0,el.selectionStart).replace(/[ \u00a0\u202f]/g,'').length;
      let at=0, count=0;
      while(at<grouped.length && count<logical) { if(grouped[at]!==' ') count++; at++; }
      el.value=grouped;
      el.setSelectionRange(at,at);
    }
    return grouped;
  }
  const isLoan = e => e.categoryID === e.kind+'.loan';
  const payMonth = e => e.categoryID==='income.salary' ? (e.salaryMonth || e.day.slice(0,7)) : null;
  const opposite = kind => kind==='expense' ? 'income' : 'expense';
  const loanTitle = e => e.loanID ? (e.kind==='income' ? 'Qarz qaytdi' : 'Qarzni qaytardim') : (e.kind==='income' ? 'Qarz oldim' : 'Qarz berdim');
  const newState = () => ({version:1,opening:0,mode:'calendar',entries:[],categories:clone(defaults),defaultIDs:{}});
  let state, index, undo, undoTimer, overviewFilter, draft, settingsDraft, history, report, renderAgain;
  let unavailable=false;
  function comparePosition(a,b) { return a.day.localeCompare(b.day) || a.offset-b.offset; }
  function buildIndex(s) {
    if (s.version!==1 || !Number.isSafeInteger(s.opening) || Math.abs(s.opening)>MAX || !['salary','calendar'].includes(s.mode)) fail('store');
    const cats=new Map(s.categories.map(c=>[c.id,c]));
    const entries=new Map(s.entries.map(e=>[e.id,e]));
    if (entries.size!==s.entries.length || cats.size!==s.categories.length) fail('store');
    for(const c of s.categories) if(!c.id || !KINDS[c.kind] || !String(c.name).trim()) fail('category');
    for(const [kind,id] of Object.entries(s.defaultIDs)) if(cats.get(id)?.kind!==kind || cats.get(id)?.archived) fail('category');
    const paid=new Map(), starts=new Map(), firstOffset=new Map();
    s.entries.forEach((e,offset)=>{
      if(!Number.isSafeInteger(e.amount) || e.amount<=0 || e.amount>MAX) fail('amount');
      if(cats.get(e.categoryID)?.kind!==e.kind || !KINDS[e.kind] || (e.planned && (e.kind!=='expense' || isLoan(e)))) fail('category');
      if(typeof e.note!=='string' || characterCount(e.note)>300) fail('note');
      if(!validDay(e.day) || (e.salaryMonth && (!payMonth(e) || !validDay(e.salaryMonth+'-01')))) fail('date');
      if(isLoan(e) && !e.loanID) { if(!validDay(e.dueDay) || e.dueDay<e.day) fail('loan'); }
      else if(e.dueDay || (e.loanID && !isLoan(e))) fail('loan');
      if(e.loanID) {
        const loan=entries.get(e.loanID), previous=paid.get(e.loanID)||0;
        if(!loan || !isLoan(loan) || loan.loanID || loan.kind===e.kind || loan.day>e.day || loan.amount-previous<e.amount) fail('loan');
        paid.set(loan.id,previous+e.amount);
      }
      if(!e.planned && !firstOffset.has(e.day)) firstOffset.set(e.day,offset);
      const month=payMonth(e), pos={day:e.day,offset};
      if(month && (!starts.has(month) || comparePosition(pos,starts.get(month))<0)) starts.set(month,pos);
    });
    const cycles=[];
    const sorted=Array.from(starts).sort(([id,a],[jd,b])=>a.day.localeCompare(b.day)||id.localeCompare(jd));
    let next=null;
    for(let i=sorted.length-1;i>=0;i--) {
      const [id,start]=sorted[i];
      const last=next ? (start.day===next.day || firstOffset.get(next.day)!==next.offset ? next.day : shiftDay(next.day,-1)) : null;
      const boundary=next && comparePosition(next,start)<0 ? next : start;
      cycles.unshift({id,start:boundary,next,last}); next=boundary;
    }
    return {entries,cats,paid,cycles};
  }
  function load() {
    if(state || unavailable) return;
    try { const loaded=App.get(KEY,null) || newState(); index=buildIndex(loaded); state=loaded; }
    catch (_) { unavailable=true; }
  }
  function commit(next) {
    const updated=buildIndex(next);
    App.set(KEY,next);
    state=next; index=updated;
    // Widget or alarm failures must not make a durable entry look unsaved.
    try { sync(); } catch (_) { App.toast('Yozuvlar saqlandi. Vidjet va eslatmalar ilova qayta ochilganda yangilanadi.'); }
  }
  function totals(entries) {
    let income=0n,expense=0n,planned=0n,loanIn=0n,loanOut=0n;
    for(const e of entries) {
      const value=BigInt(e.amount);
      if(e.planned) planned+=value;
      else if(isLoan(e)) { if(e.kind==='income') loanIn+=value; else loanOut+=value; }
      else if(e.kind==='income') income+=value; else expense+=value;
    }
    return {income,expense,planned,loanIn,loanOut,loanDifference:loanIn-loanOut,difference:income-expense+loanIn-loanOut};
  }
  const remaining = e => e.amount-(index.paid.get(e.id)||0);
  const loanStatus = e => remaining(e)===0 ? 'closed' : remaining(e)===e.amount ? 'open' : 'partial';
  const catLabel = c => c.name + (fold(c.name)==='qarz' && c.id!==c.kind+'.loan' ? ' · Oddiy kategoriya' : '') + (c.archived ? ' · Arxivlangan' : '');
  const primaryCat = kind => state.defaultIDs[kind] || state.categories.find(c=>c.kind===kind && !c.archived)?.id;
  function defaultFilter() { return {type:'month',months:[today().slice(0,7)],pay:state.mode==='salary',current:state.mode==='salary',start:today(),end:today(),categories:[]}; }
  function currentCycle() { return index.cycles.filter(c=>c.start.day<=today()).slice(-1)[0]; }
  function chosenCycles(f) { return f.current ? [currentCycle()].filter(Boolean) : index.cycles.filter(c=>f.months.includes(c.id)); }
  function matchesPeriod(f, e, offset, cycles) {
    if(f.type==='all') return true;
    if(f.type==='range') return e.day>=f.start && e.day<=f.end;
    if(!f.pay) return f.months.includes(e.day.slice(0,7));
    if(!cycles.length) return f.current && e.planned && (!index.cycles.length || e.day<index.cycles[0].start.day);
    const month=payMonth(e), pos={day:e.day,offset};
    return cycles.some(c=>{
      if(month) return month===c.id;
      if(e.planned) return (!c.next || e.day<c.next.day) && (f.current || e.day>=c.start.day);
      const cap=[today(),c.start.day,c.last || ''].sort().pop();
      return e.day<=cap && comparePosition(pos,c.start)>=0 && (!c.next || comparePosition(pos,c.next)<0);
    });
  }
  function periodEntries(f) {
    const cycles=f.pay ? chosenCycles(f) : [];
    return state.entries.filter((e,i)=>matchesPeriod(f,e,i,cycles)).sort((a,b)=>b.day.localeCompare(a.day)||b.created-a.created||a.id.localeCompare(b.id));
  }
  function periodEnd(f) {
    if(f.type==='all') return '9999-12-31';
    if(f.type==='range') return f.end;
    return monthEnd(f.months.slice().sort().pop());
  }
  function closing(f) {
    const cycle=f.pay ? chosenCycles(f).slice(-1)[0] : null;
    const day=cycle ? (cycle.last || [today(),cycle.start.day].sort().pop()) : f.pay ? today() : periodEnd(f);
    const amounts=totals(state.entries.filter((e,offset)=>{
      if(!cycle || !cycle.next) return e.day<=day;
      const month=payMonth(e);
      if(cycle.start.day===cycle.next.day && e.day===cycle.next.day && month && index.cycles.some(c=>c.id===month && c.start.day===cycle.start.day)) return month<=cycle.id;
      return comparePosition({day:e.day,offset},cycle.next)<0;
    }));
    return {day,amounts,value:BigInt(state.opening)+amounts.difference};
  }
  function periodName(f) {
    if(f.type==='all') return 'Barcha davrlar';
    if(f.type==='range') return f.start===f.end ? dayName(f.start) : dayName(f.start)+' – '+dayName(f.end);
    if(!f.current && f.months.length>1) return `${f.months.length} ta oylik tanlangan`;
    if(f.pay) { const c=chosenCycles(f)[0]; return c ? monthName(c.id).replace(' ',' oyligi · ') : 'Oylik davri'; }
    return monthName(f.months[0]);
  }
  function adjacent(f,step) {
    if(f.type!=='month' || f.months.length>1) return null;
    const next=clone(f);
    if(state.mode==='salary') {
      const current=currentCycle()?.id || today().slice(0,7), selected=f.current ? current : f.months[0];
      const ids=Array.from(new Set([current,...index.cycles.map(c=>c.id),...state.entries.filter(e=>!payMonth(e)).map(e=>e.day.slice(0,7))])).sort();
      const m=step<0 ? ids.filter(m=>m<selected).pop() : ids.find(m=>m>selected);
      if(!m) return null;
      next.months=[m]; next.current=m===current; next.pay=next.current || index.cycles.some(c=>c.id===m);
    } else {
      const m=shiftMonth(f.months[0],step); if(!validDay(m+'-01')) return null; next.months=[m];
    }
    return next;
  }
  function sync() {
    load(); if(!state) return;
    App.widget('hisob','Hisob','Yozuv qo‘shish');
    const now=Date.now(), stamps=App.get('hisob.loanTimes',{}), enabled=App.enabled('hisob') && App.permissions().notifications;
    const next={}, plan=[];
    for(const e of state.entries) {
      if(!enabled || !e.dueDay || e.dueDay<today() || !remaining(e)) continue;
      const morning=localDate(e.dueDay,9).getTime(), old=stamps[e.id];
      const at=old && old.day===e.dueDay ? old.at : Math.max(now+2000,morning);
      next[e.id]={day:e.dueDay,at};
      // Keep overdue same-day events in the native plan until Android delivers the alarm.
      plan.push({id:e.id,at,title:e.note || 'Qarz eslatmasi',body:`Bugun ${cash(remaining(e))} ${e.kind==='expense'?'qaytishi kerak.':'qaytarishingiz kerak.'}`,sound:true});
    }
    App.notifyPlan('hisob',plan.sort((a,b)=>a.at-b.at));
    if(JSON.stringify(stamps)!==JSON.stringify(next)) App.set('hisob.loanTimes',next);
  }
  let events=[];
  function listen(type,fn) { const id=events.push(fn)-1; return `data-${type}="${id}"`; }
  function button(html,fn,cls='',attrs='') { return `<button type="button" class="${cls}" ${listen('click',fn)} ${attrs}>${html}</button>`; }
  function run(fn) { try { fn(); } catch(err) { App.toast(err.message || errors.store); } }
  const paths={
    incomeCircle:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M12 7v10m-4-4 4 4 4-4',
    expenseCircle:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M12 17V7m-4 4 4-4 4 4',
    wallet:'M4 6h15a2 2 0 0 1 2 2v11H5a3 3 0 0 1-3-3V6a3 3 0 0 1 3-3h12v3M21 10h-5a2.5 2.5 0 0 0 0 5h5',
    keyboard:'M2 4h20v12H2ZM5 8h1m2 0h1m2 0h1m2 0h1m2 0h1M5 11h1m2 0h1m2 0h1m2 0h1m2 0h1M8 14h8m-8 5 4 2 4-2',
    transport:'M5 4c0-2 14-2 14 0v13H5ZM5 11h14M7 17v3m10-3v3M8 14h1m6 0h1',
    home:'M2 11l10-8 10 8M5 10v11h5v-6h4v6h5V10',health:'M8 6V3h8v3M3 7h18v13H3ZM12 10v7m-3.5-3.5h7',shopping:'M4 7h16l1 14H3ZM8 9V6a4 4 0 0 1 8 0v3',other:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0ZM7.9 12h.2m3.8 0h.2m3.8 0h.2',
    salary:'M3 5h18v14H3ZM3 10h18m-15 5h5',extra:'M3 7h18v13H3ZM8 7V4h8v3M3 12c4 3 14 3 18 0',gift:'M3 10h18v4H3ZM5 14v7h14v-7M12 10v11M12 10c-7 0-9-5-5-6 2 0 4 2 5 6Zm0 0c7 0 9-5 5-6-2 0-4 2-5 6Z',
    loan:'M3 8h17l-4-4M21 16H4l4 4',tag:'M3 4v7l9 10 9-9-9-9H4ZM7 7h.2',note:'M4 20l4-1L21 6l-3-3L5 16ZM15 6l3 3',person:'M12 21a9 9 0 1 0 0-18 9 9 0 1 0 0 18ZM6 18c1-5 11-5 12 0M15 9a3 3 0 1 1-6 0 3 3 0 1 1 6 0Z',info:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0ZM12 10v6m0-9h.01',
    share:'M12 15V2m-4 4 4-4 4 4M7 9H4v12h16V9h-3',down:'m6 6 11 11m0-8v8H9',up:'M6 17 17 6m-8 0h8v8',remove:'M3 6h18M9 6V3h6v3M6 7l1 14h10l1-14M10 10v7m4-7v7',more:'M4 12h.1m7.9 0h.1m7.9 0h.1',selected:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0Zm-14 0 3 3 7-7',circle:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0Z',sort:'m8 4 4-3 4 3m-4-3v19m-4-3 4 3 4-3',list:'M8 5h13M8 12h13M8 19h13M3 5h.2M3 12h.2M3 19h.2',star:'m12 2 3.1 6.1 6.7 1-4.9 4.8 1.2 6.7-6.1-3.2-6.1 3.2 1.2-6.7-4.9-4.8 6.7-1Z'
  };
  const filledIcons={
    food:'M3 2q.6-1 1.2 0v5h1.3V2q.6-1 1.2 0v5H8V2q.6-1 1.2 0l.4 6q0 2-2.1 3l.2 10a1.6 1.6 0 0 1-3.2 0l.2-10Q2.6 10 2.6 8ZM18.5 1q1.2-.3 1.2 1v19a1.6 1.6 0 0 1-3.2 0l.1-7h-2.1Q14 5 18.5 1Z',
    pen:'M3 21l1.1-4L16 5l3 3L7 20Zm14-17 1.4-1.4a1.5 1.5 0 0 1 2.1 0l.9.9a1.5 1.5 0 0 1 0 2.1L20 7Z',
    dateBadge:'M4 2h16a2.5 2.5 0 0 1 2.5 2.5v15A2.5 2.5 0 0 1 20 22H4a2.5 2.5 0 0 1-2.5-2.5v-15A2.5 2.5 0 0 1 4 2ZM4 7v12.5h16V7ZM10 9h1.5v1.5H10ZM14 9h1.5v1.5H14ZM6 13h1.5v1.5H6ZM10 13h1.5v1.5H10ZM14 13h1.5v1.5H14ZM6 16h1.5v1.5H6ZM10 16h1.5v1.5H10Z'
  };
  function glyph(name,size=20) {
    if(filledIcons[name])return `<svg aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" fill="currentColor" fill-rule="evenodd"><path d="${filledIcons[name]}"/></svg>`;
    if(!paths[name]) return App.glyph(name,size);
    return `<svg aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="${paths[name]}"/></svg>`;
  }
  const catIcon=c=>{const key=c.id.split('.')[1];return paths[key]||filledIcons[key]?key:'tag';};
  const swatches=['#755294','#35639a','#55549c','#9f542d','#16756f','#9d4965','#586c33','#336f85','#926411','#aa473a','#2d7453','#5c6082'];
  const darkSwatches=['#bea0d9','#74a9d7','#ac9dd7','#f1ae83','#58bdaa','#e295ae','#a5be82','#8dc0cd','#e9c45d','#fa9385','#76d698','#a7b3df'];
  function catColor(c,palette=document.documentElement.dataset.theme==='dark'?darkSwatches:swatches) {
    const i=state.categories.filter(s=>s.kind===c.kind && s.id!==s.kind+'.loan').findIndex(s=>s.id===c.id);
    return i<0?'var(--green)':palette[i%palette.length];
  }
  const badge=(name,color)=>`<span class="lg-icon" style="--tint:${color}">${glyph(name,19)}</span>`;
  const settingLabel=(title,value)=>`<span class="lg-copy"><small>${esc(title)}</small><b>${esc(value)}</b></span>`;
  const card=(html,cls='')=>`<div class="card lg-card ${cls}">${html}</div>`;
  const section=title=>`<h2>${esc(title)}</h2>`;
  const heading=t=>`<div class="lg-section-label">${esc(t)}</div>`;
  const detail=(title,value,match)=>`<div class="lg-detail"><span>${esc(title)}</span><strong${match?` data-match="${esc(match)}"`:''}>${esc(value)}</strong></div>`;
  const headIcon=(label,icon,fn)=>({label,icon,run:()=>run(fn)});
  const headText=(label,fn,disabled=false)=>({label,text:label,run:()=>run(fn),disabled});
  const emptyCard=(title,body)=>card(glyph('wallet',23)+`<div><b>${esc(title)}</b><p>${esc(body)}</p></div>`,'lg-empty');
  function sheetBackground() {
    const scene=document.getElementById('scene'), previous=scene.cloneNode(true);
    // Shadow DOM isolates the frozen background’s IDs and accessible controls from the live sheet.
    const layer=document.createElement('div');layer.className='lg-underlay';layer.setAttribute('aria-hidden','true');layer.inert=true;
    const shadow=layer.attachShadow({mode:'closed'});
    for(const style of document.querySelectorAll('link[rel=stylesheet]'))shadow.appendChild(style.cloneNode());
    previous.style.cssText='height:100%;margin:0;padding-top:'+getComputedStyle(scene).paddingTop+';border-radius:0';
    const top=scene.querySelector('#main').scrollTop;
    const bar=previous.querySelector('#toolbar'), original=scene.querySelector('#toolbar');
    bar.style.height=getComputedStyle(original).height;
    previous.querySelector('#title').style.fontSize=getComputedStyle(scene.querySelector('#title')).fontSize;
    shadow.appendChild(previous);
    return {layer,restore(){previous.querySelector('#main').scrollTop=top;}};
  }
  let stopKeyboard=()=>{}, addObserver, reportObserver;
  function clearLayer(keep){
    const current=document.querySelector('.lg-underlay');
    if(current && current!==keep)current.remove();
    stopKeyboard();
    addObserver?.disconnect();
    reportObserver?.disconnect();
  }
  function keyboardBar(root) {
    if(!window.Device)return;
    const bar=document.createElement('div');bar.className='lg-keyboard-bar';bar.hidden=true;
    const close=document.createElement('button');close.type='button';close.setAttribute('aria-label','Klaviaturani yopish');close.innerHTML=glyph('keyboard',23);
    close.onclick=()=>document.activeElement?.blur();bar.appendChild(close);document.getElementById('scene').appendChild(bar);
    const update=()=>{
      const active=root.contains(document.activeElement) && document.activeElement.matches('textarea,input:not([type=checkbox])');
      bar.hidden=!active;
    };
    root.addEventListener('focusin',update);root.addEventListener('focusout',update);
    stopKeyboard=()=>{bar.remove();stopKeyboard=()=>{};};
  }
  function view(title,html,back,refresh,chrome={}) {
    clearLayer(chrome.underlay?.layer);renderAgain=refresh; events=[];
    App.page(title,'<div id="ledger" class="lg">'+html()+'</div>',back);
    App.chrome({kind:back?'sheet':'root',tabs:!back,...chrome});
    const root=document.getElementById('ledger'), handlers=events;
    if(chrome.underlay) {
      if(!chrome.underlay.layer.isConnected)document.body.insertBefore(chrome.underlay.layer,document.body.firstChild);
      root.classList.add('lg-detent');
      const scene=document.getElementById('scene'), cap=chrome.medium?'48dvh':Math.ceil(root.scrollHeight+102)+'px';
      scene.style.setProperty('--lg-height',cap);
      chrome.underlay.restore();
    }
    function bind(container) {
      for(const type of ['click','change','input'])container.addEventListener(type,e=>{
        const el=e.target.closest('[data-'+type+']');
        if(el && container.contains(el))run(()=>handlers[Number(el.dataset[type])](el,e));
      });
    }
    bind(root);
    const footer=root.querySelector('.lg-footer');
    if(footer) {App.dock('.lg-footer');if(!root.contains(footer))bind(footer);}
  }
  let fieldID=0;
  function field(label,html) {
    const id='ledger-field-'+(++fieldID);
    return `<div class="lg-field"><label for="${id}">${esc(label)}</label>${html.replace(/^<(input|select|textarea)\b/,'<$1 id="'+id+'"')}</div>`;
  }
  const selection=(label,items,chosen,onChange)=>field(label,`<select ${listen('change',el=>onChange(el.value))}>${items.map(([v,t])=>`<option value="${esc(v)}"${v===chosen?' selected':''}>${esc(t)}</option>`).join('')}</select>`);
  function check(label,checked,fn) {return `<label class="lg-check"><span>${esc(label)}</span><input type="checkbox" role="switch" ${checked?'checked':''} ${listen('change',el=>fn(el.checked))}></label>`;}
  function segmented(items,selected,fn) {return `<div class="lg-segments">${items.map(([id,label])=>button(esc(label),()=>fn(id),selected===id?'lg-selected':'',`aria-pressed="${selected===id}"`)).join('')}</div>`;}
  function datePicker(title,selected,accept,cancel,min='1900-01-01',max='9999-12-31') {
    const underlay=sheetBackground(),start=selected<min?min:selected>max?max:selected;
    let month=(validDay(start)?start:today()).slice(0,7);
    const render=()=>view(title,()=>calendarGrid(month,selected,accept,value=>{month=value;render();},min,max),cancel,null,{underlay});
    render();
  }
  function calendarGrid(month,selected,accept,browse,min,max,through) {
      const first=localDate(month+'-01'), skip=(first.getDay()+6)%7, len=Number(monthEnd(month).slice(8));
      let days='<span></span>'.repeat(skip);
      for(let i=1;i<=len;i++) {
        const date=month+'-'+pad(i);
        const style=selected===date||through===date?'selected':through&&date>selected&&date<through?'between':date===today()?'today':'';
        days+=button(String(i),()=>accept(date),'lg-day '+style,`aria-label="${esc(dayName(date))}" ${date<min||date>max?'disabled':''}`);
      }
      const move=step=>browse(shiftMonth(month,step));
      return `<div class="lg-calendar"><div class="lg-calendar-top"><label>${esc(monthName(month))} ⌄<input type="month" aria-label="Oy va yil" min="${min.slice(0,7)}" max="${max.slice(0,7)}" value="${month}" ${listen('change',el=>{if(validDay(el.value+'-01'))browse(el.value);})}></label>${button(glyph('back'),()=>move(-1),'',`aria-label="Oldingi oy" ${month<=min.slice(0,7)?'disabled':''}`)}${button(glyph('chevron'),()=>move(1),'',`aria-label="Keyingi oy" ${month>=max.slice(0,7)?'disabled':''}`)}</div><div class="lg-calendar-grid">${['Du','Se','Ch','Pa','Ju','Sh','Ya'].map(d=>'<small>'+d+'</small>').join('')}${days}</div></div>`;
  }
  function dayRow(label,day,fn,back,min,max,icon='calendar') {
    return button((icon?badge(icon,'var(--green)'):'')+settingLabel(label,dayName(day))+glyph('chevron',14),()=>datePicker(label,day,value=>{fn(value);back();},back,min,max),'lg-fieldrow');
  }
  function undoBar() {
    if(!undo || undo.until<=Date.now()) return '';
    return `<div class="lg-undo">Yozuv o‘chirildi ${button('Tiklash',()=>{
      if(!undo || undo.until<=Date.now()) fail('Yozuvni tiklash uchun berilgan 10 soniya o‘tdi.');
      const next=clone(state); next.entries.splice(undo.at,0,undo.entry); commit(next); undo=null; renderAgain();
    })}</div>`;
  }
  function confirmSheet(title,message,label,onConfirm) {
    const dialog=document.createElement('dialog');dialog.className='lg-confirm-dialog';
    dialog.innerHTML=`<div class="lg-confirm-group"><b>${esc(title)}</b><p>${esc(message)}</p><button data-yes>${esc(label)}</button></div><button data-no>Bekor qilish</button>`;
    document.body.appendChild(dialog);dialog.addEventListener('close',()=>dialog.remove());
    dialog.querySelector('[data-no]').onclick=()=>dialog.close();dialog.querySelector('[data-yes]').onclick=()=>{dialog.close();run(onConfirm);};
    dialog.addEventListener('click',ev=>{if(ev.target===dialog)dialog.close();});dialog.showModal();
  }
  function deleteEntry(e,done) {
    confirmSheet('Yozuv o‘chirilsinmi?','O‘chirilgan yozuvni 10 soniya ichida tiklashingiz mumkin.','O‘chirish',()=>{
      const next=clone(state),at=next.entries.findIndex(row=>row.id===e.id);if(at<0)fail('missing');
      next.entries.splice(at,1);commit(next);undo={entry:e,at,until:Date.now()+10000};
      clearTimeout(undoTimer);undoTimer=setTimeout(()=>{undo=null;document.querySelector('.lg-undo')?.remove();},10000);done();
    });
  }
  function entryLabel(e) { return e.note || (isLoan(e) ? loanTitle(e) : index.cats.get(e.categoryID).name); }
  function entryBadge(c) {
    const color=c.kind==='income'?'var(--green)':'var(--lg-expense)';
    return badge(catIcon(c),c.id===c.kind+'.loan'?color:`var(--lg-${c.kind}-icon,${catColor(c,swatches)})`);
  }
  function statusBadge(e) {
    if(!e.planned && (!isLoan(e) || e.loanID))return '';
    const status=e.planned?'planned':loanStatus(e);
    const label=e.planned?TYPES.planned:LOAN_STATES[status];
    return `<small class="lg-status ${status}">${glyph(status==='closed'?'verify':'clock',14)}${label}</small>`;
  }
  function dayTotalRow(incoming,outgoing,loan=false) {
    if(!incoming && !outgoing)return '';
    const title=loan?'Jami qarz':'Jami', amounts=[], labels=[title];
    if(incoming) {
      amounts.push(`<span class="${loan?'lg-loan-amount':'income'}">+${money(incoming)}</span>`);
      labels.push((loan?'Olingan qarz ':'Kirim ')+cash(incoming));
    }
    if(outgoing) {
      amounts.push(`<span class="${loan?'lg-loan-amount':'negative'}">−${money(outgoing)}</span>`);
      labels.push((loan?'Berilgan qarz ':'Chiqim ')+cash(outgoing));
    }
    return `<div class="lg-day-total" role="group" aria-label="${esc(labels.join(', '))}"><span aria-hidden="true">${title}</span><span class="lg-day-amounts" aria-hidden="true">${amounts.join(' / ')}</span></div>`;
  }
  function dayTotal(entries) {
    const transactions=entries.filter(e=>!e.planned);
    if(transactions.length<2)return '';
    const {income,expense,loanIn,loanOut}=totals(transactions);
    return dayTotalRow(income,expense)+dayTotalRow(loanIn,loanOut,true);
  }
  function groups(entries,back,limit) {
    let html='';
    for(let start=0;start<Math.min(entries.length,limit);) {
      const day=entries[start].day, title=(day===today()?'Bugun · ':'')+dayName(day);
      html+=`<h3 class="lg-day">${title}</h3><div class="card lg-list">`;
      // Include the entire day even if the row limit cuts through it.
      let end=start;
      while(end<entries.length && entries[end].day===day) {
        const e=entries[end++];
        if(end>limit)continue;
        const c=index.cats.get(e.categoryID);
        const due=e.dueDay && remaining(e)>0;
        const date=due && (e.dueDay.slice(0,4)===day.slice(0,4)
          ? Number(e.dueDay.slice(8))+'-'+MONTHS[Number(e.dueDay.slice(5,7))-1].toLowerCase() : dayName(e.dueDay));
        const subtitle=due ? 'Qaytarish muddati · '+date
          : e.note || c.archived ? catLabel(c) : '';
        const text=`<span class="lg-text"><b>${esc(entryLabel(e))}</b>${subtitle?`<small>${esc(subtitle)}</small>`:''}</span>`;
        html+=button(entryBadge(c)+text+statusBadge(e)+`<strong class="lg-value ${e.kind}">${e.kind==='income'?'+':'−'}${money(e.amount)}</strong>`,()=>openEntry(e.id,back),'lg-entry');
      }
      html+=dayTotal(entries.slice(start,end))+'</div>';
      start=end;
    }
    return html;
  }
  function openEntry(id,back) {
    const e=index.entries.get(id); if(!e) {back();return;}
    if(isLoan(e) && !e.loanID) loanDetail(id,back); else startEditor(e,null,back);
  }
  function cycleCaption(cycle) {
    const first=cycle.start.day, last=cycle.last;
    if(!last)return dayName(first)+'dan boshlab';
    if(first===last)return dayName(first);
    const names=['yan','fev','mar','apr','may','iyun','iyul','avg','sen','okt','noy','dek'];
    const short=day=>Number(day.slice(8))+'-'+names[Number(day.slice(5,7))-1];
    return short(first)+(first.slice(0,4)===last.slice(0,4)?'':' '+first.slice(0,4))+' – '+short(last)+' '+last.slice(0,4);
  }
  function monthBar(f,apply) {
    const prev=adjacent(f,-1), next=adjacent(f,1), cycle=f.pay && f.months.length===1 ? chosenCycles(f)[0] : null;
    const caption=cycle ? cycleCaption(cycle) : f.pay && f.months.length===1 ? (index.cycles.length?'Birinchi oylik hali boshlanmagan':'Birinchi oylik tushumini kiriting') : '';
    const title=cycle && cycle.start.day.slice(0,4)===cycle.id.slice(0,4)
      ? MONTHS[Number(cycle.id.slice(5,7))-1]+' oyligi' : periodName(f);
    const previous=prev?button(glyph('back',18),()=>apply(prev),'','aria-label="Oldingi oy"'):'';
    const following=next?button(glyph('chevron',18),()=>apply(next),'','aria-label="Keyingi oy"'):'';
    return `<div class="card lg-pager lg-month-pager">${previous}<span><b>${esc(title)}</b>${caption?`<small>${esc(caption)}</small>`:''}</span>${following}</div>`;
  }
  function home() {
    load(); if(!state) {view('Hisob',()=>card(esc(errors.store)),undefined,null);return;}
    if(!overviewFilter) overviewFilter=defaultFilter();
    const f=overviewFilter, entries=periodEntries(f), t=totals(entries), balance=closing(f), available=balance.value-t.planned;
    view('Hisob',()=>{
      let html=monthBar(f,filter=>{overviewFilter=filter;home();});
      const balanceText=cash(balance.value), plannedText=t.planned>0n?cash(t.planned):null;
      html+=`<div class="card lg-balance"><div class="muted">Sarflash mumkin</div><div class="lg-hero ${available<0n?'expense':'income'}">${money(available)} <span>so‘m</span></div>`+
        button(detail('Umumiy qoldiq',balanceText,plannedText)+glyph('info',17),()=>balancePage(f),'lg-link');
      if(plannedText)html+=button(detail('Rejalashtirilgan chiqim',plannedText,balanceText)+glyph('chevron',14),()=>startHistory(true),'lg-link');
      html+='</div>';
      html+=`<div class="lg-summary"><span>Kirim <b class="income">${t.income?'+':''}${money(t.income)}</b></span><span>Chiqim <b class="expense">${t.expense?'−':''}${money(t.expense)}</b></span></div>`;
      if(state.entries.some(e=>e.dueDay>=today() && remaining(e)>0) && App.permissions && !App.permissions().notifications) html+=button('Qarz eslatmalari uchun bildirishnomaga ruxsat bering',()=>App.notificationSettings(),'lg-warning');
      html+=button('Yozuvlar tarixi '+glyph('chevron',18),()=>startHistory(false),'lg-heading-button');
      if(f.pay || state.mode==='salary' || f.months.includes(today().slice(0,7))) {
        const recent=entries.filter(e=>!e.loanID);
        html+=recent.length ? groups(recent,home,5) : emptyCard(`Bu ${f.pay?'davr':'oy'}da yozuvlar yo‘q`,'Kirim yoki chiqimni kiritish uchun «+» tugmasini bosing.');
      }
      return html+'<div class="lg-footer">'+undoBar()+button(glyph('plus',28),add,'primary lg-add-entry','aria-label="Yozuv qo‘shish"')+'</div>';
    },undefined,home,{actions:[
      headIcon('Oy hisoboti','chart',()=>startReport(f)),
      headIcon('Davrlarni taqqoslash','compare',startComparison),
      headIcon('Hisob sozlamalari','sliders',startSettings)
    ]});
    // Keep amounts clear of the floating button as they scroll past its top edge.
    const main=document.getElementById('main'), addButton=document.querySelector('#dock .lg-add-entry');
    const overlap=main.getBoundingClientRect().bottom-addButton.getBoundingClientRect().top;
    if(overlap>0) {
      addObserver=new IntersectionObserver(changes=>{
        for(const row of changes) row.target.classList.toggle('lg-beside-add',row.boundingClientRect.bottom>row.rootBounds.bottom);
      },{root:main,rootMargin:`0px 0px -${overlap}px 0px`,threshold:[0,1]});
      main.querySelectorAll('.lg-day-total,.lg-entry').forEach(row=>addObserver.observe(row));
    }
  }
  function balancePage(f) {
    const underlay=sheetBackground(),b=closing(f), t=b.amounts;
    view('Umumiy qoldiq',()=>heading(dayName(b.day)+' holatiga')+card(`<p class="muted">Umumiy qoldiq</p><div class="lg-hero ${b.value<0?'negative':'income'}">${cash(b.value)}</div>`)+card(detail('Boshlang‘ich qoldiq',cash(state.opening))+detail('Jami kirim',signedCash(t.income))+detail('Jami chiqim',signedCash(-t.expense))+(t.loanIn?detail('Qarz bo‘yicha kelgan pul',signedCash(t.loanIn)):'')+(t.loanOut?detail('Qarz bo‘yicha berilgan pul',signedCash(-t.loanOut)):'')),home,null,{underlay,medium:true});
  }
  function add() { load(); if(state) startEditor(null,null,home); else home(); }
  function startEditor(e,loan,back) {
    const day=e?.day || (loan && loan.day>today()?loan.day:today()), kind=e?.kind || (loan?opposite(loan.kind):'expense');
    draft={id:e?.id || null,kind,categoryID:e?.categoryID || (loan?kind+'.loan':primaryCat(kind)),day,dueDay:e?.dueDay || day,loanID:e?.loanID || loan?.id || null,
      amount:e ? money(e.amount) : '',digits:2,note:e?.note ?? loan?.note ?? '',planned:!!e?.planned,salaryMonth:e?.salaryMonth || '',paymentDay:today(),fixed:!!(e?.loanID || loan),back};
    editor();
    if(!e)document.getElementById('lg-amount')?.focus({preventScroll:true});
  }
  function addCategory(kind,done,cancel) {
    let name='';
    function save() {
      const clean=name.trim(); if(!clean || characterCount(clean)>30 || state.categories.some(c=>c.kind===kind && !c.archived && fold(c.name)===fold(clean))) fail('duplicate');
      const next=clone(state),id=uid();next.categories.push({id,kind,name:clean,archived:false});commit(next);done(id);
    }
    function chrome() {return {kind:'sheet',tabs:false,actions:[headText('Saqlash',save,!name.trim() || characterCount(name.trim())>30)]};}
    function draw() {view('Yangi kategoriya',()=>heading(KINDS[kind]+' kategoriyasi')+`<input class="lg-new-name" aria-label="Kategoriya nomi" placeholder="Kategoriya nomi" value="${esc(name)}" maxlength="60" ${listen('input',el=>{name=el.value;App.chrome(chrome());})}><p class="lg-footnote">Ko‘pi bilan 30 belgi.</p>`+heading('Mavjud kategoriyalar')+categoryList(kind,draw),cancel,null,chrome());}
    draw();
  }
  function editor() {
    const d=draft,old=index.entries.get(d.id),loan=index.entries.get(d.loanID),permitted=loan?remaining(loan)+(old?.loanID===loan.id?old.amount:0):0;
    const title=old?.planned?'Chiqim rejasi':d.fixed && !old?'Qarz to‘lovini kiritish':old?'Yozuvni tahrirlash':'Yangi yozuv';
    function chrome() {
      let amount=0;try{amount=parseMoney(d.amount,false,d.digits);}catch(_){}
      const disabled=!amount || !!(loan && (amount>permitted || d.day<loan.day));
      const confirm=document.getElementById('lg-confirm-plan');if(confirm)confirm.disabled=disabled;
      return {kind:'sheet',tabs:false,actions:[headText('Saqlash',()=>saveEntry(false),disabled)]};
    }
    function selectCat(id) {d.categoryID=id;d.loanID=null;if(isLoan(d)){d.planned=false;d.datesOpen=false;}editor();}
    function categoryPicker() {
      const cats=state.categories.filter(c=>c.kind===d.kind && (!c.archived || c.id===old?.categoryID) && (!old?.planned || c.id!=='expense.loan'));
      view('Kategoriya',()=>card(cats.map(c=>button(glyph(catIcon(c),21)+`<span>${esc(catLabel(c))}</span>`+glyph(d.categoryID===c.id?'selected':'circle'),()=>selectCat(c.id),'lg-option '+(d.categoryID===c.id?'chosen':''),`style="--tint:${catColor(c)}"`)).join('')+button(glyph('plus',18)+' Kategoriya qo‘shish',()=>addCategory(d.kind,selectCat,categoryPicker),'lg-option lg-add-cat'),'lg-options'),editor,null,{kind:'push'});
    }
    function repaymentHint() {
      const el=document.querySelector('#ledger [data-preview]');if(!el || !loan)return;
      let amount;try{amount=parseMoney(d.amount,false,d.digits);}catch(_){el.textContent='';return;}
      const left=permitted-amount;
      el.textContent=left<0?'To‘lov qolgan qarzdan ko‘p.':left===0?'Bu to‘lov bilan qarz to‘liq qaytariladi.':'To‘lovdan keyingi qarz: '+cash(left);
    }
    const setDay=day=>{d.day=day;if(d.dueDay<day)d.dueDay=day;};
    view(title,()=>{
      const changeKind=kind=>{const wasLoan=isLoan(d);d.kind=kind;d.categoryID=wasLoan?kind+'.loan':primaryCat(kind);d.loanID=null;d.datesOpen=false;if(kind==='income')d.planned=false;editor();};
      let html=d.fixed ? card(`<small>${glyph(d.kind==='income'?'down':'up',16)} ${d.kind==='income'?'Menga qaytarilgan pul':'Men qaytargan pul'}</small><h2>${esc(entryLabel(loan))}</h2><p>Qarz qoldig‘i · ${cash(permitted)}</p>`,'lg-repay-intro') : old?.planned?'':segmented(Object.entries(KINDS),d.kind,changeKind);
      const amountLabel=d.fixed?'Qaytarilgan summa':'Summa';
      const unit=String(d.digits), units=[['2','so‘m'],['5','ming so‘m'],['8','million so‘m']];
      html+=card(`<div class="lg-amount-top"><label for="lg-amount">${amountLabel}</label>${loan?button('To‘liq summa',()=>{d.amount=money(permitted,d.digits);editor();},'lg-flat'):''}</div><div class="lg-amount-row"><input id="lg-amount" type="text" inputmode="decimal" value="${esc(d.amount)}" placeholder="0" autocomplete="off" ${listen('input',el=>{d.amount=groupInput(el);repaymentHint();App.chrome(chrome());})}><select aria-label="Birlik" style="width:${d.digits===2?3:d.digits===5?5.8:6.8}em" ${listen('change',el=>{const digits=Number(el.value);if(d.amount.trim())d.amount=money(parseMoney(d.amount,false,d.digits),digits);d.digits=digits;editor();})}>${units.map(([v,t])=>`<option value="${v}" ${v===unit?'selected':''}>${t}</option>`).join('')}</select></div>`,'lg-amount-card');
      const c=index.cats.get(d.categoryID);
      if(!d.fixed) {
        html+=button(entryBadge(c)+settingLabel('Kategoriya',catLabel(c))+glyph('chevron',14),categoryPicker,'card lg-fieldrow');
        if(old && !isLoan(old) && isLoan(d)) {
          const options=state.entries.filter(e=>!e.loanID && isLoan(e) && e.kind!==d.kind && e.day<=d.day && remaining(e)>0);
          if(options.length) html+=card(selection('Qaysi qarz uchun?', [['','Yangi qarz'],...options.map(e=>[e.id,entryLabel(e)+' · '+cash(remaining(e))])],d.loanID||'',id=>{d.loanID=id||null;editor();}));
        }
        html+=`<label class="card lg-fieldrow lg-note">${badge('pen','var(--ink)')}<span class="lg-copy"><small>Izoh</small><textarea aria-label="Izoh" rows="1" maxlength="600" placeholder="Izoh yozing (ixtiyoriy)" ${listen('input',el=>{d.note=el.value;el.style.height='auto';el.style.height=el.scrollHeight+'px';})}>${esc(d.note)}</textarea></span></label>`;
      }
      if(!old && d.kind==='expense' && !isLoan(d)) {
        const label=d.planned?'Rejadagi to‘lov sanasi':'Sana';
        html+=card(button(badge('dateBadge','var(--ink)')+(d.datesOpen?'<b>Sana</b>':settingLabel(label,dayName(d.day)))+`<span class="lg-caret ${d.datesOpen?'opened':''}">${glyph('chevron',14)}</span>`,()=>{d.datesOpen=!d.datesOpen;editor();},'lg-fieldrow')+(d.datesOpen?check('Rejalashtirish',d.planned,on=>{d.planned=on;editor();})+dayRow(d.planned?label:'Chiqim sanasi',d.day,setDay,editor,undefined,undefined,null)+(d.planned&&state.mode==='salary'?`<small>Hisob davri · ${esc(hintPeriod(d.day))}</small>`:''):''),'lg-datecard');
      } else html+=card(dayRow(d.planned?'Rejadagi sana':'Sana',d.day,setDay,editor,loan?.day),'lg-datecard');
      if(d.categoryID==='income.salary' && state.mode==='salary') {
        const m=d.salaryMonth||d.day.slice(0,7);
        html+=card(`<div class="lg-paymonth"><b>Qaysi oy uchun?</b>${button(glyph('back',15),()=>{if(m>'1900-01')d.salaryMonth=shiftMonth(m,-1);editor();},'lg-flat','aria-label="Oldingi oylik oyi"')}<span>${esc(monthName(m))}</span>${button(glyph('chevron',15),()=>{if(m<'9999-12')d.salaryMonth=shiftMonth(m,1);editor();},'lg-flat','aria-label="Keyingi oylik oyi"')}</div>`);
      }
      if(isLoan(d) && !loan)html+=card(dayRow('Qaytarish sanasi',d.dueDay,value=>{d.dueDay=value;},editor,d.day),'lg-datecard');
      if(loan)html+='<p data-preview class="lg-preview-hint" aria-live="polite"></p>';
      if(old?.planned)html+=card(dayRow('To‘langan sana',d.paymentDay,v=>{d.paymentDay=v;},editor,undefined,today()),'lg-datecard')+`<small class="lg-footnote">Hisob davri · ${esc(hintPeriod(d.paymentDay))}</small>`+button('To‘landi',()=>saveEntry(true),'primary lg-wide',`id="lg-confirm-plan" ${chrome().actions[0].disabled?'disabled':''}`);
      if(old)html+=button(glyph('remove',17)+(old.planned?' Rejani o‘chirish':' Yozuvni o‘chirish'),()=>deleteEntry(old,d.back),'lg-wide lg-flat lg-danger');
      return html;
    },d.back,null,chrome());
    const root=document.getElementById('ledger');root.classList.add('lg-editor');keyboardBar(root);
    repaymentHint();
  }
  function hintPeriod(day) {
    if(!validDay(day)) return '';
    if(state.mode==='calendar') return monthName(day.slice(0,7));
    const c=index.cycles.filter(c=>c.start.day<=day).pop(); return c?monthName(c.id)+' oyligi':'Birinchi oylikdan oldin';
  }
  function saveEntry(confirmPlanned) {
    const d=draft,old=index.entries.get(d.id);
    if(d.id && !old || (confirmPlanned && !old?.planned)) fail('missing');
    const day=confirmPlanned?d.paymentDay:d.day,cat=index.cats.get(d.categoryID);
    if(!cat || cat.kind!==d.kind || cat.archived && old?.categoryID!==cat.id) fail('category');
    if(confirmPlanned && day>today()) fail('date');
    const entry={id:d.id||uid(),kind:d.kind,amount:parseMoney(d.amount,false,d.digits),categoryID:d.categoryID,day,note:d.note.trim(),
      created:confirmPlanned?Date.now():old?.created ?? Date.now(),planned:confirmPlanned?false:d.planned,loanID:isLoan(d)?d.loanID:null,dueDay:isLoan(d) && !d.loanID ? d.dueDay : null,
      salaryMonth:d.categoryID==='income.salary' ? (state.mode==='salary' ? d.salaryMonth || day.slice(0,7) : old?.salaryMonth || null) : null};
    if(!confirmPlanned && old && !!old.planned!==entry.planned) fail('missing');
    const next=clone(state), pos=next.entries.findIndex(e=>e.id===entry.id);
    if(pos<0) next.entries.push(entry); else if(confirmPlanned) {next.entries.splice(pos,1);next.entries.push(entry);} else next.entries[pos]=entry;
    commit(next);
    d.back();
    if(entry.dueDay && entry.dueDay>=today() && remaining(entry)>0 && App.requestNotifications) App.requestNotifications();
  }
  function loanDetail(id,back) {
    const e=index.entries.get(id); if(!e || !isLoan(e) || e.loanID) {back();return;}
    const left=remaining(e), paid=e.amount-left, refresh=()=>loanDetail(id,back);
    view('Qarz',()=>{
      let html=card(`<div class="lg-loan-title">${glyph('person')}<b>${esc(entryLabel(e))}</b>${statusBadge(e)}</div><p class="muted">${left ? e.kind==='expense'?'Menga qaytarilishi qolgan summa':'Qaytarishim qolgan summa':loanTitle(e)}</p><div class="lg-hero income">${cash(left||e.amount)}</div>`,'lg-loan-intro');
      html+=card(detail(loanTitle(e),cash(e.amount))+(paid?detail('Qaytarilgan',cash(paid)):'')+detail('Qarz sanasi',dayName(e.day))+detail('Qaytarish sanasi',dayName(e.dueDay)));
      const payments=state.entries.filter(p=>p.loanID===id).sort((a,b)=>b.day.localeCompare(a.day)||b.created-a.created);
      if(payments.length) html+=section('Qarz bo‘yicha to‘lovlar')+card(payments.map(p=>button(detail(dayName(p.day),cash(p.amount)),()=>startEditor(p,null,refresh),'lg-link')).join(''));
      if(left)html+='<div class="lg-footer">'+button(glyph('loan',18)+' Qarz to‘lovini kiritish',()=>startEditor(null,e,refresh),'primary lg-wide')+'</div>';
      return html+undoBar();
    },back,refresh,{actions:[headText('Tahrirlash',()=>startEditor(e,null,refresh))]});
  }
  const emptyOptions = () => ({kind:'',type:'all',status:''});
  function startHistory(planned) {
    history={filter:planned?clone(overviewFilter):defaultFilter(),options:{...emptyOptions(),type:planned?'planned':'all'},query:'',limit:80};
    historyPage();
  }
  function historyRows(rows,term) {
    const opt=history.options, f=history.filter;
    return rows.filter(e=>!e.loanID && (!opt.kind || e.kind===opt.kind) && (!f.categories.length || f.categories.includes(e.categoryID)) &&
      (!term || fold(e.note).includes(term) || fold(index.cats.get(e.categoryID).name).includes(term)) &&
      (opt.type==='all' || (opt.type==='planned' && e.planned) || (opt.type==='ordinary' && !e.planned && !isLoan(e)) || (opt.type==='loan' && isLoan(e) && (!opt.status || loanStatus(e)===opt.status))));
  }
  function historyPage() {
    const h=history,f=h.filter,all=periodEntries(f).filter(e=>!e.loanID);
    let actionStart;
    function reset(){h.filter=defaultFilter();h.options=emptyOptions();h.limit=80;historyPage();}
    function searchOff(){h.searching=false;h.query='';historyPage();}
    function searchOn(){h.searching=true;historyPage();document.getElementById('lg-search')?.focus();}
    function updateResults(){events.length=actionStart;document.getElementById('ledger-results').innerHTML=results();}
    function results() {
      const term=fold(h.query.trim()),rows=historyRows(all,term),labels=[];
      const t=totals(term || h.options.type==='planned' ? rows : all);
      if(f.type!=='month' || f.current!==defaultFilter().current || (!f.current && f.months.join()!==defaultFilter().months.join()))labels.push(periodName(f));
      if(h.options.kind)labels.push(KINDS[h.options.kind]);
      if(h.options.type!=='all')labels.push(h.options.status?LOAN_STATES[h.options.status]+' qarzlar':TYPES[h.options.type]);
      if(f.categories.length)labels.push(f.categories.length===1?catLabel(index.cats.get(f.categories[0])):f.categories.length+' ta kategoriya');
      let html=h.options.type==='planned'?'':`<div class="lg-count">${rows.length} ta yozuv</div>`+card(`<div class="lg-total">${glyph('incomeCircle',18)}<span>Kirim</span><strong>${signedCash(t.income)}</strong></div><div class="lg-total lg-cost">${glyph('expenseCircle',18)}<span>Chiqim</span><strong>${signedCash(-t.expense)}</strong></div>`,'lg-totals');
      if(labels.length)html+=button(esc(labels.join(' · '))+' ⊗',reset,'lg-filter-badge','aria-label="Filtrlarni tozalash"');
      if(h.options.type==='planned')html+=card(detail(`${rows.length} ta reja`,cash(t.planned)));
      if(!rows.length)html+=emptyCard('Yozuv topilmadi',term?'Boshqa izoh yoki kategoriya nomini qidiring.':'Boshqa davr, kategoriya yoki yozuv turini tanlang.')+(term?button('Qidiruvni tozalash',()=>{h.query='';historyPage();},'lg-flat'):'');
      else html+=groups(rows,historyPage,h.limit);
      if(rows.length>h.limit)html+=button('Yana ko‘rsatish',()=>{h.limit+=80;updateResults();},'lg-wide');
      return html;
    }
    view('Yozuvlar tarixi',()=>{
      let html=h.searching?`<div class="lg-search-row"><label>${glyph('search',20)}<input id="lg-search" aria-label="Qidirish" type="search" placeholder="Izoh yoki kategoriya" value="${esc(h.query)}" ${listen('input',el=>{h.query=el.value;h.limit=80;updateResults();})}></label>${button(glyph('close'),searchOff,'lg-search-close','aria-label="Bekor qilish"')}</div>`:'';
      html+=undoBar();actionStart=events.length;return html+'<div id="ledger-results">'+results()+'</div>';
    },h.searching?searchOff:home,historyPage,{kind:h.searching?'immersive':'push',tabs:false,actions:h.searching?[]:[headIcon('Filtrlar','sliders',()=>openFilter(h,historyPage)),headIcon('Qidirish','search',searchOn)]});
  }
  function openFilter(context,back) {
    const underlay=sheetBackground(),f=clone(context.filter),options=clone(context.options);
    let expanded='',periodStage='mode',months=f.current?chosenCycles(f).map(c=>c.id):f.months.slice(),changed=false;
    let year=Number((months[0]||today()).slice(0,4));
    const clear=()=>{context.filter=defaultFilter();context.options=emptyOptions();context.limit=80;back();};
    function allowed() {return state.categories.filter(c=>(!options.kind || options.kind===c.kind) && (options.type==='all' || c.id!==c.kind+'.loan') && (options.type!=='planned' || c.kind==='expense'));}
    function reconcile(){if(options.type==='loan')f.categories=[];else f.categories=f.categories.filter(id=>allowed().some(c=>c.id===id));if(options.type!=='loan')options.status='';}
    function valid(){if(f.type==='range')return validDay(f.start)&&validDay(f.end)&&f.start<=f.end;return f.type!=='month' || !!months.length || (f.current&&!changed);}
    function apply(){
      if(!valid())fail('date');
      if(f.type==='month'&&(changed||!f.current)){f.months=months.slice();f.pay=state.mode==='salary';f.current=f.pay && currentCycle()?.id===months[0];}
      if(f.type!=='month'){f.current=false;f.pay=false;}
      context.filter=f;context.options=options;context.limit=80;back();
    }
    function choice(label,on,fn){return button(`<span>${esc(label)}</span>`+glyph(on?'selected':'circle',18),fn,'lg-choice'+(on?' checked':''),`aria-pressed="${on}"`);}
    function disclosure(label,icon,value,content){
      const open=expanded===label;
      return card(button(glyph(icon,20)+`<b>${esc(label)}</b><span>${esc(!open||label==='Davr'?value:'')}</span><i class="lg-caret ${open?'opened':''}">${glyph('chevron',13)}</i>`,()=>{expanded=open?'':label;if(label==='Davr')periodStage='mode';render();},'lg-disclose',`aria-expanded="${open}"`)+(open?'<div class="lg-choice-list">'+content()+'</div>':''),'lg-filter-card');
    }
    function pickMonth(m){months=[m];changed=true;expanded='';f.months=[m];f.current=state.mode==='salary' && currentCycle()?.id===m;f.pay=state.mode==='salary';render();}
    function pickType(type){if(type!==f.type){if(type==='month'){months=[];changed=true;}if(type==='range'){f.start='';f.end='';}f.type=type;}periodStage='value';if(type==='all')expanded='';render();}
    const titles={all:'Barcha davrlar',month:'Oylik',range:'Sana oralig‘i'};
    function periodChoices(){
      if(periodStage==='mode')return Object.entries(titles).map(([v,t])=>choice(t,v===f.type,()=>pickType(v))).join('');
      if(f.type==='range')return ['start','end'].map(key=>{
        const label=key==='start'?'Boshlanish':'Tugash';
        return button(detail(label,f[key]?dayName(f[key]):'Tanlash'),()=>datePicker(label,f[key]||today(),v=>{f[key]=v;if(key==='start'&&f.end<v)f.end='';render();},render,key==='end'?f.start||undefined:undefined),'lg-choice');
      }).join('');
      if(state.mode==='salary') return index.cycles.length?index.cycles.slice().reverse().map(c=>choice(monthName(c.id)+' oyligi',months.includes(c.id),()=>pickMonth(c.id))).join(''):'<p class="muted">Birinchi oylik tushumini kiriting</p>';
      const changeYear=n=>{year=Math.max(1900,Math.min(9999,year+n));render();};
      return `<div class="lg-pager">${button(glyph('back',17),()=>changeYear(-1),'','aria-label="Oldingi yil"')}<b>${year}</b>${button(glyph('chevron',17),()=>changeYear(1),'','aria-label="Keyingi yil"')}</div>`+MONTHS.map((name,i)=>{const m=year+'-'+pad(i+1);return choice(monthName(m),months.includes(m),()=>pickMonth(m));}).join('');
    }
    function render(){
      view('Filtrlar',()=>{
        const periodValue=f.type==='month'&&changed&&!months.length?titles.month:f.type==='range'&&(!f.start||!f.end)?titles.range:periodName(f);
        let html=disclosure('Davr','calendar',periodValue,periodChoices);
        function optionsRow(key,label,icon,items){
          html+=disclosure(label,icon,Object.fromEntries(items)[options[key]],()=>items.map(([v,t])=>choice(t,options[key]===v,()=>{options[key]=v;if(options.kind==='income' && options.type==='planned')options.type='all';reconcile();expanded='';render();})).join(''));
        }
        if(context!==report) {
          optionsRow('kind','Yo‘nalish','loan',[['','Barchasi'],...Object.entries(KINDS)]);
          optionsRow('type','Yozuv turi','list',Object.entries(TYPES).filter(([id])=>!(options.kind==='income'&&id==='planned')));
        }
        if(options.type==='loan')optionsRow('status','Qarz holati','loan',[['','Barchasi'],...Object.entries(LOAN_STATES)]);
        else html+=disclosure('Kategoriya','tag',!f.categories.length?'Barchasi':f.categories.length===1?catLabel(index.cats.get(f.categories[0])):f.categories.length+' ta kategoriya',()=>choice('Barcha kategoriyalar',!f.categories.length,()=>{f.categories=[];render();})+allowed().map(c=>choice(catLabel(c)+' · '+KINDS[c.kind],f.categories.includes(c.id),()=>{f.categories=f.categories.includes(c.id)?f.categories.filter(id=>id!==c.id):[...f.categories,c.id];render();})).join(''));
        return html;
      },back,null,{kind:'sheet',underlay,leading:headText('Tozalash',clear),actions:[headText('Qo‘llash',apply,!valid())]});
    }
    render();
  }
  const daysBetween = (a,b) => Math.round((localDate(b)-localDate(a))/86400000);
  const dayNumber = key => Number(key.slice(8));
  const shortDay = key => dayNumber(key)+'-'+MONTHS[Number(key.slice(5,7))-1].slice(0,3).toLowerCase();
  function reportRange(start,end) {
    const year=' '+end.slice(0,4);
    if(start.slice(0,7)===end.slice(0,7)) {
      const month=MONTHS[Number(end.slice(5,7))-1].toLowerCase();
      return (start===end?'':dayNumber(start)+'–')+dayNumber(end)+' '+month+year;
    }
    return shortDay(start)+(start.slice(0,4)!==end.slice(0,4)?' '+start.slice(0,4):'')+' – '+shortDay(end)+year;
  }
  function reportCompact(amount,signed=false) {
    const units=['so‘m','ming','mln','mlrd'];
    let scale=100n, scaled=amount, index=0;
    // Promote rounded values like 1 000 ming to 1 mln, using the original sum each time.
    while(scaled>=1000n*100n && index<units.length-1) {
      scale*=1000n;
      scaled=(amount*100n+scale/2n)/scale;
      index++;
    }
    return (scaled*scale===amount*100n?'':'≈ ')+(signed&&amount?'+':'')+money(scaled)+' '+units[index];
  }
  function reportDelta(current,prior) {
    if(!prior)return reportCompact(current,true);
    if(current===prior)return '0%';
    const diff=current>prior?current-prior:prior-current;
    const percent=(diff*100n+prior/2n)/prior;
    return (current>prior?'+':'−')+(percent||'<1')+'%';
  }
  function comparisonRange(number,range,anchor,save,back) {
    const underlay=sheetBackground();
    let start=range?.start, end=range?.end, choosingEnd=false, month=(start||anchor||today()).slice(0,7);
    function select(date) {
      if(choosingEnd) end=date;
      else { start=date; end=null; choosingEnd=true; }
      render();
    }
    function field(label,day,isEnd) {
      return button(settingLabel(label,day?reportRange(day,day):'Tanlang'),()=>{
        choosingEnd=isEnd; month=(day||start||month).slice(0,7); render();
      },'lg-compare-date','aria-pressed="'+(choosingEnd===isEnd)+'"'+(isEnd&&!start?' disabled':''));
    }
    function render() {
      view(number+'-davr',()=>'<div class="lg-compare-pair">'+field('Boshlanishi',start,false)+field('Tugashi',end,true)+'</div>'+
        calendarGrid(month,start,select,value=>{month=value;render();},choosingEnd?start:'1900-01-01','9999-12-31',end)+
        (start?'<p class="lg-compare-caption" role="status">'+(end?(daysBetween(start,end)+1)+' kun tanlandi':'Tugash sanasini tanlang')+'</p>':'')+
        button('Tasdiqlash',()=>save({type:'range',start,end}),'primary lg-wide',start&&end?'':'disabled'),back,null,{underlay});
    }
    render();
  }

  const magnitude=value=>value<0n?-value:value;
  function compareAmounts(first,second,kind) {
    const delta=second-first;
    let percent='0%';
    if(delta && !first) percent='Yangi';
    else if(delta) {
      const tenths=(magnitude(delta)*1000n+first/2n)/first;
      percent=(delta>0n?'+':'−')+(tenths?money(tenths,1):'<0,1')+'%';
    }
    const tone=!delta?'muted':(kind==='income')===(delta>0n)?'income':'negative';
    return {first,second,delta,percent,tone};
  }

  function comparisonGroups(periods,kind,key) {
    const groups=new Map();
    periods.forEach((entries,i)=>{
      for(const entry of entries) {
        const name=key(entry);
        if(!name)continue;
        if(!groups.has(name))groups.set(name,[[],[]]);
        groups.get(name)[i].push(entry);
      }
    });
    const sum=entries=>entries.reduce((total,e)=>total+BigInt(e.amount),0n);
    return Array.from(groups,([id,entries])=>({id,entries,...compareAmounts(sum(entries[0]),sum(entries[1]),kind)}))
      .sort((a,b)=>magnitude(a.delta)===magnitude(b.delta)?a.id.localeCompare(b.id):magnitude(a.delta)>magnitude(b.delta)?-1:1);
  }

  const comparisonHint=text=>'<div class="lg-compare-hint">'+glyph('info',19)+'<span>'+esc(text)+'</span></div>';
  const rangeLength=r=>daysBetween(r.start,r.end)+1;
  function dailyAverage(amount,range) {
    const days=BigInt(rangeLength(range));
    return (amount+days/2n)/days;
  }
  function recentPair(days,end=today()) {
    return [{type:'range',start:shiftDay(end,1-2*days),end:shiftDay(end,-days)},
            {type:'range',start:shiftDay(end,1-days),end}];
  }
  function comparisonNotes([first,second]) {
    if(first.start===second.start && first.end===second.end)return 'Ikkala davr bir xil. Farqni ko‘rish uchun sanalarni o‘zgartiring.';
    const start=first.start>second.start?first.start:second.start, end=first.end<second.end?first.end:second.end;
    const notes=[];
    if(start<=end)notes.push((daysBetween(start,end)+1)+' kun ikkala davrga ham kiradi.');
    if(rangeLength(first)!==rangeLength(second))notes.push('Davrlar uzunligi har xil. Jami summalar taqqoslandi.');
    return notes.join(' ');
  }
  function comparisonTile(kind,first,second,active,select) {
    const {delta,percent,tone}=compareAmounts(first,second,kind);
    const max=first>second?first:second;
    function bar(n,amount){
      const width=max?Number(amount*10000n/max)/100:0;
      return '<small><span>'+n+'-davr</span><span>'+money(amount)+'</span></small><i aria-hidden="true"><i style="width:'+width+'%"></i></i>';
    }
    return button('<span>'+KINDS[kind]+glyph(active?'selected':'circle',18)+'</span>'+
      '<strong class="'+tone+'">'+signedCash(delta)+'</strong><b class="'+tone+'">'+esc(percent)+'</b>'+
      bar(1,first)+bar(2,second),select,'lg-compare-tile','aria-pressed="'+active+'"');
  }
  function startComparison() {
    let ranges=[null,null], kind=null;
    const exclusion='Qarzlar va rejalashtirilgan yozuvlar hisobga olinmaydi.';
    function period(range,i) {
      const label=range?reportRange(range.start,range.end):'Sanalarni tanlang';
      const open=()=>comparisonRange(i+1,range,i?ranges[0]?.end:ranges[1]?.start,value=>{ranges[i]=value;render();},render);
      const title=(i+1)+'-davr'+(range?' · '+rangeLength(range)+' kun':'');
      return button(glyph('calendar',22)+settingLabel(title,label)+glyph('chevron',16),open,'lg-fieldrow lg-compare-period');
    }
    function shortcut(days) {
      const pair=recentPair(days);
      const label=pair.map(r=>shortDay(r.start)+' – '+shortDay(r.end)).join(' → ');
      return button('<span class="lg-copy"><b>Oxirgi '+days+' kun</b><small>'+esc(label)+'</small></span>'+glyph('chevron',16),
        ()=>{ranges=pair;render();},'lg-fieldrow lg-compare-period');
    }
    function render() {
      const actions=ranges.some(Boolean)?[headText('Tozalash',()=>{ranges=[null,null];kind=null;render();})]:[];
      view('Davrlarni taqqoslash',()=>{
        const fields=ranges.map(period).join('');
        const swap=ranges.every(Boolean)?button(glyph('loan',20),()=>{ranges.reverse();render();},'lg-compare-swap','aria-label="Davrlar o‘rnini almashtirish"'):'';
        let html=card('<div>'+fields+'</div>'+swap,'lg-compare-dates');
        if(!ranges.some(Boolean))return html+section('Tezkor taqqoslash')+
          '<p class="muted">Oxirgi 7 yoki 30 kunni avvalgi shuncha kun bilan solishtiring.</p>'+card(shortcut(7)+shortcut(30),'lg-compare-quick');
        if(!ranges.every(Boolean))return html+comparisonHint((ranges[0]?'2':'1')+'-davrni ham tanlang. Farqlar avtomatik hisoblanadi.');
        const notes=comparisonNotes(ranges);
        if(notes)html+=comparisonHint(notes);
        const periods=ranges.map(r=>periodEntries(r).filter(e=>!e.planned&&!isLoan(e)));
        if(!periods.some(p=>p.length))return html+comparisonHint('Kirim va chiqim yo‘q. Boshqa sanalarni tanlang. '+exclusion);
        const [a,b]=periods.map(totals);
        const selected=kind||(a.income||b.income?'income':'expense');
        const wide=['income','expense'].some(k=>signedCash(b[k]-a[k]).length>15||money(a[k]).length+money(b[k]).length>20||compareAmounts(a[k],b[k],k).percent.length>10);
        html+='<p class="lg-compare-caption">2-davrning 1-davrga nisbatan farqi</p><div class="lg-compare-pair lg-compare-totals'+(wide?' lg-compare-wide':'')+'">';
        for(const k of ['income','expense'])html+=comparisonTile(k,a[k],b[k],selected===k,()=>{kind=k;render();});
        html+='</div>';
        const rows=comparisonGroups(periods,selected,e=>e.kind===selected?e.categoryID:null);
        const footnote='<p class="lg-footnote">'+exclusion+'</p>';
        if(!rows.length)return html+comparisonHint('Ikkala davrda ham '+KINDS[selected].toLowerCase()+' yo‘q.')+footnote;
        const total=compareAmounts(a[selected],b[selected],selected);
        if(rangeLength(ranges[0])!==rangeLength(ranges[1])) {
          html+='<p>Kunlik o‘rtacha '+KINDS[selected].toLowerCase()+' · '+money(dailyAverage(total.first,ranges[0]))+
            ' → '+cash(dailyAverage(total.second,ranges[1]))+'</p>';
        }
        html+=section(KINDS[selected]+(total.delta>0n?' nega oshdi?':total.delta<0n?' nega kamaydi?':' o‘zgarmadi'));
        const drivers=[rows.find(r=>r.delta>0n),rows.find(r=>r.delta<0n)].filter(Boolean);
        if(total.delta<0n)drivers.reverse();
        if(drivers.length)html+=comparisonHint(drivers.map(r=>'«'+index.cats.get(r.id).name+'» bo‘yicha summa '+cash(magnitude(r.delta))+'ga '+(r.delta>0n?'oshdi.':'kamaydi.')).join(' '));
        const list=rows.map(row=>{
          const c=index.cats.get(row.id);
          const amounts=money(row.first)+' → '+money(row.second);
          return button(badge(catIcon(c),catColor(c))+'<span class="lg-copy"><b>'+esc(catLabel(c))+'</b><small>'+amounts+'</small></span>'+
            '<span class="lg-compare-diff '+row.tone+'"><b>'+(row.delta>0n?'+':'')+money(row.delta)+'</b><b>'+esc(row.percent)+'</b></span>'+glyph('chevron',13),
            ()=>comparisonDetail(row,ranges,render),'lg-entry');
        }).join('');
        html+=card(list+'<div class="lg-compare-total"><b>Jami farq</b><b class="'+total.tone+'">'+signedCash(total.delta)+'</b></div>','lg-list lg-compare-list');
        if(rows.some(r=>!r.first))html+='<p class="lg-footnote">«Yangi» belgisi 1-davrda summa nol bo‘lganini bildiradi. Bunda foiz hisoblanmaydi.</p>';
        return html+footnote;
      },home,render,{kind:'push',actions});
    }
    render();
  }

  function comparisonDetail(row,ranges,back) {
    const c=index.cats.get(row.id);
    view(catLabel(c),()=>{
      let html=card('<div class="lg-detail"><b>2-davrdagi farq</b><b class="'+row.tone+'">'+esc(row.percent)+'</b></div>'+
        '<h2 class="'+row.tone+'">'+signedCash(row.delta)+'</h2><small>'+money(row.first)+' → '+cash(row.second)+'</small>','lg-balance');
      const top=comparisonGroups(row.entries,c.kind,e=>e.note.trim())[0];
      if(top?.delta)html+=comparisonHint('«'+top.id+'» '+(!top.first||!top.second?
        'faqat '+(top.first?'1':'2')+'-davrda qayd etilgan ('+cash(magnitude(top.delta))+').':'bo‘yicha farq '+signedCash(top.delta)+'.'));
      ranges.forEach((range,i)=>{
        html+='<div class="lg-detail"><h2>'+(i+1)+'-davr · '+row.entries[i].length+' ta yozuv</h2><small>'+reportRange(range.start,range.end)+'</small></div>';
        const list=row.entries[i].map(e=>'<div class="lg-entry">'+badge(catIcon(c),catColor(c))+
          '<span class="lg-copy"><b>'+esc(entryLabel(e))+'</b><small>'+dayName(e.day)+'</small></span><span>'+money(e.amount)+'</span></div>').join('');
        html+=card((list||'<small>Yozuvlar yo‘q</small>')+detail('Jami',cash(i?row.second:row.first)),'lg-compare-entries');
      });
      return html;
    },back,null,{kind:'push'});
  }

  function reportData(f,kind) {
    const entries=periodEntries(f).filter(e=>!f.categories.length||f.categories.includes(e.categoryID));
    const actual=e=>!e.planned&&!isLoan(e)&&e.kind===kind;
    const cycle=f.pay?chosenCycles(f)[0]:null;
    let start,end,prior=null;
    if(f.type==='all') {
      start=entries.at(-1)?.day||today(); end=entries[0]?.day||today();
    } else if(f.type==='range') {
      start=f.start;end=f.end;
    } else if(cycle) {
      start=cycle.start.day;end=cycle.last||today();
      const last=index.cycles[index.cycles.indexOf(cycle)-1];
      if(last)prior={start:last.start.day,end:last.last,filter:{...f,current:false,months:[last.id]}};
    } else {
      start=(f.current?today().slice(0,7):f.months[0])+'-01';
      end=monthEnd(start.slice(0,7));
      prior={start:shiftMonth(start.slice(0,7),-1)+'-01',end:shiftDay(start,-1)};
    }
    if(f.type!=='all') {
      const partial=start<=today()&&(end>today()||(cycle&&!cycle.last));
      if(partial)end=today();
      if(end<start)end=start;
      const duration=daysBetween(start,end);
      if(!prior)prior={start:shiftDay(start,-duration-1),end:shiftDay(start,-1)};
      else if(partial)prior.end=[prior.end,shiftDay(prior.start,duration)].sort()[0];
    }
    const rows=entries.filter(e=>e.day<=end);
    const previous=prior?periodEntries(prior.filter||{type:'range',start:prior.start,end:prior.end})
      .filter(e=>actual(e)&&e.day<=prior.end&&(!f.categories.length||f.categories.includes(e.categoryID))):[];
    function sum(values) {
      const map=new Map();
      for(const row of values)map.set(row.categoryID,(map.get(row.categoryID)||0n)+BigInt(row.amount));
      return map;
    }
    const filtered=rows.filter(actual),current=sum(filtered),old=sum(previous);
    const sorted=Array.from(current).sort(([a,v],[b,w])=>v===w?catLabel(index.cats.get(a)).localeCompare(catLabel(index.cats.get(b))):v>w?-1:1);
    const ids=Array.from(new Set([...sorted.map(([id])=>id),...old.keys()]));
    return {start,end,prior,rows:filtered,current,old,sorted,ids,t:totals(rows),last:totals(previous)[kind]};
  }
  function bindReportRing(sorted,total,select) {
    const ring=document.getElementById('lg-ring');
    if(!ring)return;
    const slices=[];
    let sum=0n;
    for(const [id,value] of sorted) {
      const start=Number(sum)/Number(total);
      sum+=value;
      slices.push({id,start,end:Number(sum)/Number(total)});
    }
    function drawRing() {
      const w=ring.clientWidth,scale=window.devicePixelRatio||1;
      ring.width=ring.height=Math.round(w*scale);
      const ctx=ring.getContext('2d');
      ctx.scale(scale,scale);
      ctx.lineWidth=w*0.135;
      for(const slice of slices) {
        const gap=slices.length===1?0:Math.min(0.002,(slice.end-slice.start)/5);
        ctx.strokeStyle=catColor(index.cats.get(slice.id));
        ctx.beginPath();ctx.arc(w/2,w/2,(w-ctx.lineWidth)/2,2*Math.PI*(slice.start+gap-0.25),2*Math.PI*(slice.end-gap-0.25));ctx.stroke();
      }
    }
    ring.onclick=e=>{
      const dx=e.offsetX-ring.clientWidth/2,dy=e.offsetY-ring.clientHeight/2;
      if(Math.hypot(dx,dy)<ring.clientWidth*0.32)return;
      const point=(Math.atan2(dx,-dy)/(2*Math.PI)+1)%1;
      const hit=slices.find(s=>s.end>point);
      if(hit)select(hit.id);
    };
    reportObserver=new ResizeObserver(drawRing);
    reportObserver.observe(ring);
  }
  function startReport(f) {
    report={filter:clone(f),options:emptyOptions(),kind:'expense',category:null,limit:80,expanded:false};
    reportPage();
  }
  function reportPage() {
    const r=report,f=r.filter,kind=r.kind;
    const data=reportData(f,kind);
    const {start,end,prior,rows,current,old,sorted,ids,t,last}=data,total=t[kind];
    const selected=ids.includes(r.category)?r.category:null;
    const heading=kind==='expense'?'Xarajatlar tarkibi':'Kirimlar tarkibi';
    const title=f.type==='month'&&!f.pay?'Oy hisoboti':'Davr hisoboti';
    const period=f.type==='all'?periodName(f):reportRange(start,end);
    function share() {
      const lines=[title,period,'','Kirim  '+cash(t.income),'Chiqim  '+cash(t.expense),'Qarzlar farqi  '+signedCash(t.loanDifference),'Qoldiqdagi o‘zgarish  '+signedCash(t.difference)];
      if(prior)lines.push(reportRange(prior.start,prior.end)+' · '+KINDS[kind]+'  '+cash(last));
      if(ids.length)lines.push('',heading,...ids.map(id=>catLabel(index.cats.get(id))+'  '+cash(current.get(id)||0n)+(prior?'  '+reportDelta(current.get(id)||0n,old.get(id)||0n):'')));
      App.share(lines.join('\n'));
    }
    function update(changes) {
      Object.assign(r,{limit:80,category:null,expanded:false},changes);
      reportPage();
    }
    function select(id,row) {
      const main=document.getElementById('main'),scroll=main.scrollTop;
      const top=row?.getBoundingClientRect().top;
      const close=(row||!prior)&&selected===id;
      update({category:close?null:id,expanded:r.expanded});
      const target=document.querySelectorAll('.lg-change-row')[ids.indexOf(id)];
      if(row&&target) {
        main.scrollTop=target.getBoundingClientRect().top-top;
        if(!close&&target.getBoundingClientRect().bottom+90>main.getBoundingClientRect().bottom)
          target.scrollIntoView({block:'center'});
      } else if(target)target.scrollIntoView({block:'start'});
      else main.scrollTop=scroll;
    }
    function arrow(step) {
      let target=adjacent(f,step);
      if(f.type==='range') {
        const shift=step*(daysBetween(f.start,f.end)+1);
        target={...f,start:shiftDay(f.start,shift),end:shiftDay(f.end,shift)};
        if(!validDay(target.start)||!validDay(target.end))target=null;
      }
      return button(glyph(step<0?'back':'chevron',17),()=>update({filter:target}),'',
        'aria-label="'+(step<0?'Oldingi':'Keyingi')+' davr"'+(target?'':' disabled'));
    }
    function distribution() {
      if(!total)return emptyCard(heading,kind==='expense'?'Bu davrda to‘langan chiqim yo‘q.':'Bu davrda kirim yo‘q.');
      const toggle=()=>{r.expanded=!r.expanded;reportPage();};
      const header=button(heading+glyph('chevron',14),sorted.length>4?toggle:()=>select(selected||sorted[0][0]),'lg-heading-button');
      const list=sorted.slice(0,r.expanded?sorted.length:4).map(([id,value])=>{
        const c=index.cats.get(id);
        const pct=value*100n<total?'&lt;1%':String((value*100n+total/2n)/total)+'%';
        return button('<i></i><span>'+esc(catLabel(c))+'</span><b>'+pct+'</b>',()=>select(id),'lg-share-row',
          'style="--tint:'+catColor(c)+'" aria-pressed="'+(id===selected)+'"');
      }).join('');
      const more=sorted.length>4?button(r.expanded?'Yig‘ish':'Yana '+(sorted.length-4)+' ta',toggle,'lg-flat'):'';
      return card(header+'<div class="lg-distribution"><div class="lg-ring-wrap"><canvas id="lg-ring" aria-hidden="true"></canvas>'+
        '<div><b>'+reportCompact(total).replace(' so‘m','')+'</b><small>so‘m</small></div></div><div>'+list+more+'</div></div>'+(!prior&&selected?details():''));
    }
    function changes() {
      if(!prior||!ids.length)return '';
      return card('<div class="lg-changes-head"><h2>O‘zgarishlar</h2><small>so‘m</small></div>'+ids.map(id=>{
        const c=index.cats.get(id),amount=current.get(id)||0n;
        const open=id===selected;
        return button(badge(catIcon(c),catColor(c))+'<span class="lg-text"><b>'+esc(catLabel(c))+'</b></span><strong>'+esc(reportCompact(amount))+'</strong>'+glyph('chevron',13),
          row=>select(id,row),'lg-change-row','aria-expanded="'+open+'"')+(open?details():'');
      }).join(''),'lg-changes');
    }
    function details() {
      const categoryEntries=rows.filter(e=>e.categoryID===selected),c=index.cats.get(selected);
      let lastDay='',lines='';
      for(const row of categoryEntries.slice(0,r.limit)) {
        if(lastDay!==row.day){lines+='<h3>'+esc(dayName(row.day))+'</h3>';lastDay=row.day;}
        lines+=button('<span>'+esc(row.note||catLabel(c))+'</span><b class="'+kind+'">'+(kind==='income'?'+':'−')+cash(row.amount)+'</b>'+glyph('chevron',13),()=>openEntry(row.id,reportPage),'lg-report-entry');
      }
      if(!categoryEntries.length)lines='<div class="muted">Bu davrda yozuv yo‘q.</div>';
      if(categoryEntries.length>r.limit)lines+=button('Yana ko‘rsatish',()=>{
        const main=document.getElementById('main'),scroll=main.scrollTop;
        r.limit+=80;reportPage();main.scrollTop=scroll;
      },'lg-wide');
      if(categoryEntries.length>1)lines+=detail('Jami · '+categoryEntries.length+' ta yozuv',cash(current.get(selected)));
      return '<div class="lg-report-entries" style="--tint:'+catColor(c)+'">'+lines+'</div>';
    }
    view(title,()=>{
      const middle=button(glyph('calendar',17)+' '+esc(period),()=>openFilter(r,()=>update({})),'lg-report-period');
      const dates='<div class="card lg-pager lg-report-pager">'+arrow(-1)+middle+arrow(1)+'</div>';
      const kinds=['income','expense'].map(k=>button('<span>'+glyph(k==='income'?'down':'up',16)+' '+KINDS[k]+'</span><b>'+cash(t[k])+'</b>',()=>update({kind:k}),k+(kind===k?' selected':''),'aria-pressed="'+(kind===k)+'"')).join('');
      const summary=card('<div class="lg-report-kinds">'+kinds+'</div>'+(t.loanIn||t.loanOut?detail('Qarzlar farqi',signedCash(t.loanDifference)):'')+detail('Qoldiqdagi o‘zgarish',signedCash(t.difference)));
      return dates+summary+distribution()+changes()+undoBar();
    },home,reportPage,{kind:'push',actions:[headIcon('Hisobotni ulashish','share',share)]});
    bindReportRing(sorted,total,select);
  }
  function startSettings() { settingsDraft={mode:state.mode,opening:state.opening?money(state.opening):'',kind:'expense'}; settingsPage(); }
  function categoryHasHistory(id) { return state.entries.some(e=>e.categoryID===id) || (undo?.entry.categoryID===id && undo.until>Date.now()); }
  function deleteCategory(c,back=settingsPage) {
    const used=categoryHasHistory(c.id), count=state.entries.filter(e=>e.categoryID===c.id).length;
    confirmSheet(`«${c.name}» kategoriyasi ${used?'arxivlansinmi':'o‘chirilsinmi'}?`,used?`${count} ta yozuvdagi nomi va summalari saqlanadi. Yangi yozuvlarda ko‘rinmaydi.`:'Bu kategoriya ishlatilmagan va butunlay o‘chiriladi.',used?'Arxivlash':'O‘chirish',()=>{
      if(c.id===c.kind+'.loan' || c.id===c.kind+'.other' || (state.mode==='salary' && c.id==='income.salary')) fail('Bu doimiy kategoriyani o‘chirib bo‘lmaydi.');
      const next=clone(state); if(categoryHasHistory(c.id)) next.categories.find(cat=>cat.id===c.id).archived=true; else next.categories=next.categories.filter(cat=>cat.id!==c.id);
      if(primaryCat(c.kind)===c.id) next.defaultIDs[c.kind]=c.kind+'.other'; commit(next); back();
    });
  }
  function categoryList(kind,refresh,controls='') {
    return card(controls+state.categories.filter(c=>c.kind===kind && !c.archived).map(c=>{
      const primary=c.id===primaryCat(kind),loan=c.id===kind+'.loan',permanent=c.id===kind+'.other' || (c.id==='income.salary'&&state.mode==='salary');
      const content=glyph(catIcon(c),21)+`<span>${esc(catLabel(c))}</span>`+(primary?'<small class="lg-primary-tag">'+glyph('star',13)+' Asosiy</small>':'');
      if(loan)return `<div class="lg-cat-line" style="--tint:${catColor(c)}">${content}</div>`;
      const makePrimary=()=>{const next=clone(state);next.defaultIDs[kind]=c.id;commit(next);refresh();};
      function menu(){
        const dlg=document.createElement('dialog');dlg.className='lg-menu-dialog';
        dlg.innerHTML=`<div class="lg-menu-name">${esc(c.name)}</div><button data-primary>Asosiy qilish ${glyph('star',16)}</button>`+(permanent?'':`<button data-remove class="lg-danger">${categoryHasHistory(c.id)?'Arxivlash':'O‘chirish'} ${glyph('remove',16)}</button>`)+`<button data-close>Bekor qilish</button>`;
        document.body.appendChild(dlg);dlg.addEventListener('close',()=>dlg.remove());dlg.addEventListener('click',ev=>{if(ev.target===dlg || ev.target.closest('[data-close]'))dlg.close();});
        dlg.querySelector('[data-primary]').onclick=()=>{dlg.close();run(makePrimary);};const remove=dlg.querySelector('[data-remove]');if(remove)remove.onclick=()=>{dlg.close();deleteCategory(c,refresh);};dlg.showModal();
      }
      return button(content+glyph('more',18),menu,'lg-cat-line',`style="--tint:${catColor(c)}"`);
    }).join(''),'lg-options');
  }
  function settingsPage() {
    const s=settingsDraft;
    function save(){
      const next=clone(state);next.opening=parseMoney(s.opening.trim()||'0',true);next.mode=s.mode;
      if(s.mode==='salary'){const c=next.categories.find(c=>c.id==='income.salary');if(c)c.archived=false;else next.categories.push(clone(defaults.find(c=>c.id==='income.salary')));}
      const changed=next.mode!==state.mode;commit(next);if(changed)overviewFilter=defaultFilter();home();
    }
    view('Hisob sozlamalari',()=>{
      let html=heading('Hisob davri')+card([['calendar','Kalendar oyi','Hisob davri har oyning 1-kunida boshlanadi.'],['salary','Oylikdan oylikkacha','Davr shu oy uchun birinchi oylik tushgan kuni boshlanadi. Keyingi qismlar ham shu davrga qo‘shiladi.']].map(([id,title,desc])=>button(`<span><b>${glyph(id==='calendar'?'calendar':'loan',18)} ${title}</b><small>${desc}</small></span>`+glyph(s.mode===id?'selected':'circle'),()=>{s.mode=id;settingsPage();},'lg-mode-option',`aria-pressed="${s.mode===id}"`)).join(''),'lg-options');
      html+=heading('Boshlang‘ich qoldiq')+card(`<label class="lg-opening"><span>Summa</span><input aria-label="Boshlang‘ich qoldiq, so‘m" type="text" inputmode="text" value="${esc(s.opening)}" placeholder="0" ${listen('input',el=>{s.opening=groupInput(el,true);})}><span>so‘m</span></label>`,'lg-options')+'<p class="lg-footnote">Hisobni boshlagan kuningizda qancha pul bor edi? Qoldiq manfiy bo‘lsa, summa oldiga minus qo‘ying.</p>';
      html+=heading('Kategoriyalar')+categoryList(s.kind,settingsPage,segmented(Object.entries(KINDS),s.kind,k=>{s.kind=k;settingsPage();}))+'<p class="lg-footnote">Yangi yozuv ochilganda asosiy kategoriya avtomatik tanlanadi.</p>';
      return html+card(button(glyph('plus',18)+' Kategoriya qo‘shish',()=>addCategory(s.kind,settingsPage,settingsPage),'lg-option lg-add-cat'),'lg-options');
    },home,null,{actions:[headText('Saqlash',save)]});
  }
  function open(id) { load(); if(!state) {home();return;} if(id==='add') add(); else if(index.entries.has(id)) openEntry(id,home); else home(); }
  App.register('hisob',{show:home,hide(){clearLayer();renderAgain=null;},refresh(){if(renderAgain)renderAgain();},add,open,sync});
})();
