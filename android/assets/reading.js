
(() => {
  'use strict';
  const esc = value => App.esc(String(value ?? ''));
  const $ = id => document.getElementById(id);
  const hour = 3600000, day = 24 * hour;
  const bookPath = 'content/books/NasihatBooks/';
  const remoteBooks = 'https://qa-assistant.uz/yordamchi/books/';
  const glyph=(name,size=21)=>App.glyph(name,size);
  const button=(name,title,value='',cls='')=>`<button type="button" class="${cls}" data-act="${name}" data-val="${esc(value)}">${esc(title)}</button>`;
  const icon=(name,title,art,value='',size=21)=>`<button type="button" class="rd-icon" data-act="${name}" data-val="${esc(value)}" aria-label="${esc(title)}">${glyph(art,size)}</button>`;
  const labeled=(name,title,art,value='',cls='')=>`<button type="button" class="rd-labeled ${cls}" data-act="${name}" data-val="${esc(value)}">${glyph(art,18)}<span>${esc(title)}</span></button>`;
  const link=(name,title,sub='',value='')=>`<button type="button" class="rd-menuitem" data-act="${name}" data-val="${esc(value)}"><span><strong>${esc(title)}</strong>${sub?`<small>${esc(sub)}</small>`:''}</span>${glyph('chevron',13)}</button>`;
  const card=(inner,cls='')=>`<div class="card ${cls}">${inner}</div>`;
  const section=(title,rows,foot='')=>`<section class="rd-section">${title?`<h3>${esc(title)}</h3>`:''}${card(rows,'rd-formgroup')}${foot?`<small>${esc(foot)}</small>`:''}</section>`;
  const check=(id,title,on,caption='')=>`<label class="rd-check rd-formrow"><span>${esc(title)}${caption?`<small>${esc(caption)}</small>`:''}</span><input id="${id}" type="checkbox" role="switch" ${on?'checked':''}></label>`;
  const select=(id,title,options,value)=>`<label class="rd-input-label rd-formrow"><span>${esc(title)}</span><span class="rd-picker"><select id="${id}">${options.map(([key,label])=>`<option value="${esc(key)}"${String(key)===String(value)?' selected':''}>${esc(label)}</option>`).join('')}</select><i aria-hidden="true">⌃<br>⌄</i></span></label>`;
  const search=title=>`<label class="rd-search">${glyph('search',18)}<input id="rd-search" type="search" aria-label="${esc(title)}" placeholder="${esc(title)}" autocomplete="off"></label>`;
  const emptySearch=title=>`<div class="rd-empty-search"><strong>${esc(title)}</strong>${button('clearSearch','Qidiruvni tozalash')}</div>`;
  function clearSearch(){const input=$('rd-search');input.value='';input.oninput();input.blur();}
  function segments(id,title,options,value,extra='') {
    return `<fieldset class="rd-segment-field ${extra}"><legend>${esc(title)}</legend><div class="rd-segments">${options.map(([key,label])=>`<label class="${key===value?'selected':''}"><input type="radio" name="${id}" value="${esc(key)}" ${key===value?'checked':''}><span>${esc(label)}</span></label>`).join('')}</div></fieldset>`;
  }
  function step(label,value,key,choices) {
    const index=choices.indexOf(value);
    return `<div class="rd-step rd-formrow"><span>${esc(label)} · ${value}</span><span class="rd-step-buttons"><button data-act="step" data-val="${key}:${choices[Math.max(0,index-1)]}" aria-label="${esc(label)}ni kamaytirish" ${index===0?'disabled':''}>−</button><button data-act="step" data-val="${key}:${choices[Math.min(choices.length-1,index+1)]}" aria-label="${esc(label)}ni oshirish" ${index===choices.length-1?'disabled':''}>+</button></span></div>`;
  }
  const pad = n => String(n).padStart(2, '0');
  const formatTime = n => `${pad(Math.floor(n / 60))}:${pad(n % 60)}`;
  const parseTime = str => Number(str.slice(0,2))*60 + Number(str.slice(3,5));
  const months=['yanvar','fevral','mart','aprel','may','iyun','iyul','avgust','sentabr','oktabr','noyabr','dekabr'];
  function dateLabel(at, time=false, year=true) {
    const d=new Date(at);
    return `${d.getDate()}-${months[d.getMonth()]}${year?' '+d.getFullYear():''}${time?', '+pad(d.getHours())+':'+pad(d.getMinutes()):''}`;
  }
  function timeField(id,title,value) {
    const clock=formatTime(value);
    return `<label class="rd-input-label rd-formrow"><span>${esc(title)}</span><span class="rd-clock-value">${clock}<input id="${id}" type="time" value="${clock}"></span></label>`;
  }
  const intervals = [1,2,4,6,8,12,24].map(n=>[n,`Har ${n} soatda`]);
  function memo(store, key, load) {
    if (!store.has(key)) store.set(key, Promise.resolve().then(load).catch(err => { store.delete(key); throw err; }));
    return store.get(key);
  }
  const jsonAsset = async path => JSON.parse(await App.asset(path));
  let viewVersion = 0, cleanup = () => {}, currentView = '';
  function leave() {
    cleanup(); cleanup = () => {};
    currentView = ''; viewVersion++;
  }
  function page(module,name,title,html,back,actions={},presentation={}) {
    if(App.active!==module)return null;
    const host=$('main'),oldScroll=name===currentView && ['qSettings','nSettings','vSettings','vird'].includes(name)?host.scrollTop:0;
    leave();currentView=name;
    App.page(title,`<div id="rd-root" class="rd-root rd-view-${name}">${html}</div>`,back);
    const {kind=(back?'push':'root'),tools=[],dock,tabs,fullscreen=false}=presentation;
    App.chrome({kind,fullscreen,tabs:tabs??kind==='root',actions:tools.map(([action,label,art,text])=>({label,icon:art,text,run:()=>actions[action]?.('',document.activeElement)}))});
    const root=$('rd-root');
    async function run(target){
      try {await actions[target.dataset.act]?.(target.dataset.val,target);}
      catch(error){if(root.isConnected) App.toast(error.message||'Amal bajarilmadi.');}
    }
    root.addEventListener('click',e=>{const target=e.target.closest('[data-act]');if(target && root.contains(target))run(target);});
    if(dock) {
      const control=root.querySelector(dock);
      if(control){control.onclick=e=>{e.stopPropagation();run(control);};App.dock(dock);}
    }
    if(oldScroll)host.scrollTop=oldScroll;
    return root;
  }
  function loading(module, title, back) {
    page(module, 'loading', title, card('<p>Yuklanmoqda…</p>'), back);
    return viewVersion;
  }
  function failed(module, title, retry, back) {
    page(module, 'error', title, card(`<p>Ma’lumotlarni ochib bo‘lmadi.</p>${button('retry','Qayta urinish')}`), back,{retry});
  }
  const qData = new Map();
  const qIndex = () => memo(qData,'index',()=>jsonAsset('content/reading/index.json'));
  function splitNote(value) {
    const passage = value.endsWith(');') ? value.slice(0,-1) : value;
    if (!passage.endsWith(')')) return [value,''];
    let depth = 0;
    for (let i = passage.length-1; i >= 0; i--) {
      if (passage[i] === ')') depth++;
      if (passage[i] === '(' && --depth === 0) {
        if (passage[i-1] === ' ') return [passage.slice(0,i-1),passage.slice(i+1,-1)];
        break;
      }
    }
    return [value,''];
  }
  function surah(id) {
    return memo(qData,id,async () => {
      const raw = await jsonAsset(`content/reading/s${id}.json`);
      return raw.verses.map(([p,glyphs,uthmani,simple,text],i)=>{
        const [translation,note] = splitNote(text);
        return {s:id,n:i+1,key:`${id}:${i+1}`,p,glyphs,uthmani,simple,translation,note};
      });
    });
  }
  const savedVerses = () => App.get('qori.bookmarks',[]);
  function qPrefs() {
    const dark = document.documentElement.dataset.theme === 'dark' || getComputedStyle(document.documentElement).colorScheme === 'dark';
    return Object.assign({background: dark?'black':'paper',layout:'verse',align:'right',start:'continuous',size:30,translationSize:16,translation:true,script:'tajwid',reciter:'Alafasy_128kbps'},App.get('qori.reading',{}));
  }
  function qMain() {
    return qHome().catch(() => failed('qori','Qori',qMain));
  }
  async function qHome() {
    const token = loading('qori','Qori');
    const db = await qIndex();
    if (viewVersion !== token) return;
    const selected = App.get('qori.selected',[]);
    const last = App.get('qori.position',null), plan = vPlan();
    const recent = last && db.surahs[last.s-1];
    const cards=(recent?card(link('resume','Davom etish',`${recent.name} · ${last.n}-oyat`),'rd-navcard'):'')+
      card(link('vird','Xatm rejasi',plan?'Bugungi virdni ko‘rish':'Kunlik sahifalar sonini tanlang'),'rd-navcard rd-plan-link');
    const chosen=db.surahs.filter(s=>selected.includes(s.id)).map(s=>`<button data-act="open" data-val="${s.id}" class="rd-menuline"><span>${esc(s.name)}</span><small>${s.count} oyat</small>${glyph('chevron',13)}</button>`).join('');
    page('qori','qHome','Qori',cards+`<section class="rd-section"><h3>Tanlangan suralar</h3>${card(labeled('all','Barcha suralar','search','','rd-library-action')+chosen,'rd-group')}</section>`,undefined,{
      all:qLibrary,vird:()=>vDashboard(),saved:qSaved,settings:()=>qSettings(qMain),resume:()=>reader({s:last.s,n:last.n},qMain),open:id=>reader({s:Number(id)},qMain)
    },{tools:[['saved','Saqlangan oyatlar','bookmark'],['settings','O‘qish sozlamalari','sliders']]});
  }
  async function qLibrary() {
    const db = await qIndex();
    let selected = App.get('qori.selected',[]);
    function list() {
      const query = $('rd-search').value.trim().toLocaleLowerCase();
      const found = db.surahs.filter(s=>!query || (/^\d+$/.test(query) ? s.id===Number(query) : s.name.toLocaleLowerCase().includes(query)));
      $('rd-found').innerHTML=found.map(s=>`<div class="rd-listrow"><button data-act="open" data-val="${s.id}" class="rd-surah"><span>${pad(s.id)}</span><span><b>${esc(s.name)}</b><small>${s.count} oyat</small></span></button><button data-act="toggle" data-val="${s.id}" class="rd-circle-select" aria-label="${esc(s.name)}, tanlangan sura" aria-pressed="${selected.includes(s.id)}">${glyph(selected.includes(s.id)?'check':'plus',17)}</button></div>`).join('') || emptySearch('Sura topilmadi');
    }
    page('qori','qLibrary','Barcha suralar',search('Sura nomi yoki raqami')+card('<div id="rd-found"></div>','rd-group'),qMain,{
      clearSearch,open:id=>reader({s:Number(id)},qMain),toggle:id=>{
        const n=Number(id);selected=selected.includes(n)?selected.filter(x=>x!==n):[...selected,n];
        App.set('qori.selected',selected);list();
      }
    },{kind:'sheet'});
    $('rd-search').oninput=list; list();
  }
  async function qSaved() {
    const token = loading('qori','Saqlangan oyatlar',qMain);
    const db = await qIndex();
    const keys = savedVerses();
    const verses = await Promise.all(keys.map(async key=>{const [s,n]=key.split(':').map(Number);return (await surah(s))[n-1];}));
    if (viewVersion !== token) return;
    const html=verses.map(v=>`<div class="rd-swipe">${link('open',`${db.surahs[v.s-1].name} · ${v.n}-oyat`,v.translation,v.key)}${labeled('remove','Olib tashlash','trash',v.key)}</div>`).join('');
    const body=html?card(html,'rd-group'):card(`${glyph('bookmark',34)}<h3>Saqlangan oyatlar yo‘q</h3><small>Oyat yonidagi xatcho‘pni bosing yoki Mushafda oyatni bosib turib «Saqlash»ni tanlang.</small>`,'rd-empty');
    const root=page('qori','qSaved','Saqlangan oyatlar',body,qMain,{
      remove:key=>{App.set('qori.bookmarks',savedVerses().filter(x=>x!==key));return qSaved();},
      open:key=>{const [s,n]=key.split(':').map(Number);return reader({s,n,layout:'mushaf'},qSaved);}
    });
    let x,y,row,suppress=false;
    root.addEventListener('touchstart',e=>{const t=e.touches[0];x=t.clientX;y=t.clientY;row=e.target.closest('.rd-swipe');},{passive:true});
    root.addEventListener('touchend',e=>{if(!row)return;const t=e.changedTouches[0],dx=t.clientX-x;
      if(Math.abs(dx)>50&&Math.abs(t.clientY-y)<32){row.classList.toggle('revealed',dx<0);suppress=true;setTimeout(()=>{suppress=false;},300);}
    },{passive:true});
    root.addEventListener('click',e=>{if(suppress){e.preventDefault();e.stopImmediatePropagation();}},true);
    root.addEventListener('contextmenu',e=>{const target=e.target.closest('.rd-swipe');if(target){e.preventDefault();target.classList.add('revealed');}});
  }
  const knownFonts = new Set();
  function fontFaces(verses) {
    const pages = [...new Set(verses.map(v=>v.p))].filter(p=>!knownFonts.has(p));
    if (!pages.length) return;
    const style = document.createElement('style');
    style.textContent=pages.map(p=>`@font-face{font-family:QPage${p};src:url("content/tajwid/p${p}.woff") format("woff");font-display:block}@font-palette-values --night${p}{font-family:QPage${p};base-palette:1}.rd-black .rp${p}{font-palette:--night${p}}.rp${p}{font-family:QPage${p},AmiriQuran,serif}`).join('');
    document.head.append(style); pages.forEach(p=>knownFonts.add(p));
  }
  const basmala = (v,prefs) => v.n===1 && v.s!==1 && v.s!==9 ? `<img class="rd-basmala" alt="بسم الله الرحمن الرحيم" src="content/tajwid/bismillah${prefs.background==='black'?'-dark':''}.png">`:'';
  function arabic(v,prefs,mushaf) {
    const isGlyph = prefs.script==='tajwid' || mushaf;
    const text = isGlyph ? v.glyphs : ((v.n===1 && v.s!==1 && v.s!==9) ? v.simple.split(' ').slice(4).join(' ') : v.simple);
    return `${basmala(v,prefs)}<span class="rd-qword ${isGlyph?'rp'+v.p:''}" ${isGlyph?'aria-label="'+esc(v.uthmani)+'"':''} lang="ar" ${isGlyph?'':'style="font-family:AmiriQuran,serif"'}>${esc(text)}</span>`;
  }
  function readerBody(verses,prefs,interactive=true,vird=false) {
    const mushaf=prefs.layout==='mushaf',saved=new Set(savedVerses());
    const multi=verses[0].p!==verses[verses.length-1].p;
    const multiSurah=verses[0].s!==verses[verses.length-1].s;
    return verses.map((v,i)=>{
      const footer=multi && verses[i+1]?.p!==v.p?`<div class="rd-footer" aria-label="${v.p}-sahifa">${v.p}</div>`:'';
      if(mushaf) {
        const br=prefs.start==='newLine' || (verses[i+1] && verses[i+1].s!==v.s);
        return `<span class="rd-qword" id="rv-${v.s}-${v.n}" data-key="${v.key}" ${interactive?'role="button" tabindex="0"':''}>${arabic(v,prefs,true)}</span>${footer || (br?'<br>':' ')}`;
      }
      const title=(multiSurah && v.name?v.name+' · ':'')+v.n+'-oyat';
      const audio=recitationButton(v.key,title);
      const mark=vird?'':`<button class="rd-icon rd-verse-mark" data-act="bookmark" data-val="${v.key}" aria-label="${v.n}-oyatni saqlash" ${saved.has(v.key)?'disabled':''}>${glyph('bookmark',19)}</button>`;
      const note=prefs.translation&&v.note?`<button class="rd-note" data-act="note" data-val="${v.key}" aria-expanded="false">Izoh ${glyph('chevron',12)}</button>`:'';
      return `<article class="rd-verse" id="rv-${v.s}-${v.n}" data-key="${v.key}">
        <div dir="rtl" class="rd-arabic ${prefs.script==='tajwid'?'rd-padded-arabic':''}">${arabic(v,prefs,false)}</div>
        ${prefs.translation?`<p class="rd-translation">${esc(v.translation)}</p>`:''}
        ${interactive?`<div class="rd-verse-actions">${audio}${mark}${note}</div>${note?`<p class="rd-translation rd-comment" hidden>${esc(v.note)}</p>`:''}`:''}</article>${footer}`;
    }).join('');
  }
  function sheet(verses,prefs,interactive=true,vird=false) {
    fontFaces(verses);
    const mushaf=prefs.layout==='mushaf';
    return `<div class="rd-sheet rd-${prefs.background} ${interactive?'':'rd-sample'}" style="--arabic-size:${prefs.size}px;--translation-size:${prefs.translationSize}px">
      <div ${mushaf?`class="rd-mushaf rd-arabic" dir="rtl" style="text-align:${prefs.align}"`:'class="rd-verses"'}>${readerBody(verses,prefs,interactive,vird)}</div></div>`;
  }
  function recitationButton(key,title,inPanel=false) {
    return `<button class="rd-play" data-act="audio" data-val="${key}" aria-label="${esc(title)}ni tinglash"><i>${glyph('play',16)}</i><span>${inPanel?'Tinglash':esc(title)}</span></button>`;
  }
  function playState(button,state) {
    const icon=state==='loading'?'<span class="rd-spinner"></span>':glyph(state==='playing'?'stop':'play',16);
    button.querySelector('i').innerHTML=icon;
    button.dataset.listenLabel ||= button.getAttribute('aria-label');
    button.setAttribute('aria-label',state==='idle'?button.dataset.listenLabel:'Qiroatni to‘xtatish');
    if(button.closest('.rd-markbar'))button.lastElementChild.textContent=state==='idle'?'Tinglash':'To‘xtatish';
    button.dataset.state=state;
  }
  let replayAudio,playingKey='',audioVersion=0;
  let audioContext,headphoneJob,headphoneReplay;
  function releaseHeadphones() {
    const job=headphoneJob;headphoneJob=null;
    if(!job)return;
    job.controller.abort();
    for(const node of job.nodes) {
      node.onended=null;
      try {node.stop();} catch {}
      node.disconnect();
    }
    if(audioContext?.state==='running')audioContext.suspend().catch(()=>{});
  }
  function stopAudio() {
    playingKey='';audioVersion++;releaseHeadphones();
    if (replayAudio) {replayAudio.pause();replayAudio.currentTime=0;}
    document.querySelectorAll('.rd-play[data-state]').forEach(el=>playState(el,'idle'));
  }
  async function headphonePlayback(url,version) {
    audioContext ||= new AudioContext();
    const ctx=audioContext;
    const job={controller:new AbortController(),nodes:[]};
    headphoneJob=job;
    await ctx.resume();
    let buffer=headphoneReplay?.url===url?headphoneReplay.buffer:null;
    if(!buffer) {
      const response=await fetch(App.audioSource(url),{signal:job.controller.signal});
      if(!response.ok)throw Error('Qiroat yuklanmadi.');
      const raw=await response.arrayBuffer(),bytes=raw.byteLength;
      buffer=await ctx.decodeAudioData(raw);
      if(version!==audioVersion)return;
      headphoneReplay=bytes<=2*1024*1024 && buffer.length*buffer.numberOfChannels*4<=16*1024*1024 ? {url,buffer}:null;
    }
    if(version!==audioVersion)return;
    // Both sources feed one uninterrupted device stream. A timer before opening
    // the stream would leave a sleeping Bluetooth output idle during that delay.
    const lead=ctx.createBufferSource(),voice=ctx.createBufferSource();
    lead.buffer=ctx.createBuffer(1,Math.round(ctx.sampleRate*1.2),ctx.sampleRate);
    voice.buffer=buffer;
    for(const node of [lead,voice]){node.connect(ctx.destination);job.nodes.push(node);}
    voice.onended=()=>{if(version===audioVersion)stopAudio();};
    const when=ctx.currentTime+0.03;
    lead.start(when);voice.start(when+lead.buffer.duration);
  }
  async function playVerse(key,b,prefs) {
    const wasPlaying=playingKey===key;stopAudio();
    if(wasPlaying)return;
    const version=audioVersion;
    const parts=key.split(':').map(n=>n.padStart(3,'0'));
    const url=`https://everyayah.com/data/${prefs.reciter}/${parts.join('')}.mp3`;
    playingKey=key;playState(b,'loading');
    if(App.headphoneOutput?.() && App.audioSource && window.AudioContext) {
      try {
        await headphonePlayback(url,version);
        if(version===audioVersion)playState(b,'playing');
        return;
      }catch {
        if(version!==audioVersion)return;
        releaseHeadphones();
      }
    }
    if(!replayAudio || replayAudio.error || replayAudio.src!==url)replayAudio=new Audio(url);
    const audio=replayAudio;
    audio.onended=()=>{if(version===audioVersion)stopAudio();};
    audio.onerror=()=>{if(version===audioVersion){stopAudio();App.toast('Qiroatni eshitib bo‘lmadi. Internet aloqasini tekshiring.');}};
    try {await audio.play();if(version===audioVersion)playState(b,'playing');}
    catch {if(version===audioVersion)audio.onerror();}
  }
  function saveVerse(key) {
    const saved = savedVerses();
    if (!saved.includes(key)) App.set('qori.bookmarks',[key,...saved]);
    App.toast('Oyat saqlandi');
  }
  async function reader(target,back) {
    const token=loading('qori','Qori',back);
    try {
      const db=await qIndex();
      const ids=target.p?db.pages[target.p-1]:[target.s];
      const verses=(await Promise.all(ids.map(surah))).flat().filter(v=>!target.p || target.p===v.p);
      if (viewVersion!==token) return;
      const prefs=qPrefs(); if (target.layout) prefs.layout=target.layout;
      let current=target.n ? verses.find(v=>v.n===target.n && (!target.s || v.s===target.s))||verses[0] : verses[0];
      const names=ids.map(s=>db.surahs[s-1].name).join(', '),title=target.p&&prefs.layout==='verse'?`${target.p}-sahifa`:names;
      const dark=prefs.background==='black';
      const nav=`<div class="rd-reader-tools" ${target.p?'hidden':''}><div class="rd-reader-bar">${icon('exit',target.p?'Virdga qaytish':'Suralarga qaytish','back')}
        <strong>${esc(title)}${target.p&&prefs.layout==='verse'?`<small>${esc(names)}</small>`:''}</strong>
        ${target.p?'':button('jump','Oyatga o‘tish')}${icon('settings','O‘qish sozlamalari','gear')}</div></div>`;
      const jump=`<dialog class="rd-dialog" id="rd-jump"><h3>Oyatga o‘tish</h3><p>${esc(title)} · 1–${verses.length}</p><input id="rd-num" type="number" aria-label="Oyat raqami" placeholder="Oyat raqami" min="1" max="${verses.length}" inputmode="numeric"><div>${button('cancelJump','Bekor qilish')}${button('go','O‘tish')}</div></dialog>`;
      const rail=`<div class="rd-rail" role="slider" tabindex="0" aria-label="Oyat tanlash" aria-valuemin="1" aria-valuemax="${verses.length}"><span></span></div>`;
      const root=page('qori','reader',title,nav+jump+sheet(verses.map(v=>({...v,name:db.surahs[v.s-1].name})),prefs,true,!!target.p)+
        (!target.p&&prefs.layout==='verse'?readerCredits():'')+
        `<div id="rd-markbar" class="rd-markbar" hidden></div>${verses.length>1?rail:''}`+
        (target.p?`<div class="rd-confirm-page" ${prefs.layout==='mushaf'?'hidden':''}>${labeled('complete','O‘qidim','check','','primary')}</div>`:''),back,{
        exit:back,settings:()=>qSettings(()=>reader({...target,n:current.n,s:current.s},back),target),
        jump:()=>{const el=$('rd-jump');el.showModal();$('rd-num').value='';const submit=el.querySelector('[data-act=go]');submit.disabled=true;
          $('rd-num').oninput=e=>{const n=Number(e.target.value);submit.disabled=!Number.isInteger(n)||n<1||n>verses.length;};$('rd-num').focus();},
        cancelJump:()=>$('rd-jump').close(),
        go:()=>{const v=verses[Number($('rd-num').value)-1];if(!v)return App.toast(`1–${verses.length} orasidagi raqamni kiriting.`);$('rd-jump').close();go(v,true);hideControls();},
        bookmark:(key,b)=>{saveVerse(key);b.disabled=true;if(b.closest('#rd-markbar'))closeVersePanel();},
        close:()=>closeVersePanel(),note:(_,b)=>{const note=b.closest('article').querySelector('.rd-comment');note.hidden=!note.hidden;b.setAttribute('aria-expanded',!note.hidden);},
        audio:(key,b)=>playVerse(key,b,prefs),complete:()=>confirmVirdPage(target)
      },{kind:'immersive',fullscreen:!!target.p&&prefs.layout==='mushaf'});
      root.classList.add('rd-'+prefs.background);
      const host=scrollContainer(root),toolbar=root.querySelector('.rd-reader-tools'),confirm=root.querySelector('.rd-confirm-page');
      const nodes=[...root.querySelectorAll('[data-key]')], railEl=root.querySelector('.rd-rail'),mushaf=root.querySelector('.rd-mushaf');
      const meta=document.querySelector('meta[name=theme-color]'),oldColor=meta?.content;
      if(meta)meta.content=dark?'#191c1b':prefs.background==='green'?'#d7e4d4':'#f2e4c6';
      let scrollTimer,barTimer,railTimer,longTimer,holding=false,ignoreTap=false,downX,downY,dragging=false,railIndex=0;
      function hideControls(){if($('rd-jump')?.open)return;toolbar.hidden=true;if(confirm&&mushaf)confirm.hidden=true;}
      function reveal(){closeVersePanel();toolbar.hidden=false;if(confirm)confirm.hidden=false;clearTimeout(barTimer);barTimer=setTimeout(hideControls,3000);}
      function closeVersePanel(){
        const bar=$('rd-markbar');
        if(!bar || bar.hidden)return;
        stopAudio();
        bar.hidden=true;
        root.querySelector('.rd-picked')?.classList.remove('rd-picked');
      }
      function position(v) {current=v;if(!target.p)App.set('qori.position',{s:v.s,n:v.n});}
      function go(v,highlight) {
        position(v);
        const el=$(`rv-${v.s}-${v.n}`);if(!el)return;
        el.scrollIntoView({block:'start'});
        if(highlight){el.classList.add('rd-highlight');setTimeout(()=>el.classList.remove('rd-highlight'),2200);}
      }
      function showVersePanel(el) {
        if(el.classList.contains('rd-picked'))return;
        const key=el.dataset.key,[s,n]=key.split(':').map(Number),bar=$('rd-markbar'),saved=savedVerses().includes(key);
        const title=`${db.surahs[s-1].name} · ${n}-oyat`;
        root.querySelector('.rd-bookmark-hint')?.remove();
        closeVersePanel();hideControls();el.classList.add('rd-picked');bar.hidden=false;
        bar.innerHTML=`<div>${icon('close','Yopish','close')}<b>${esc(title)}</b></div>
          <div class="rd-selection-actions">${recitationButton(key,title,true)}
          <button class="primary rd-labeled" data-act="bookmark" data-val="${key}" ${saved?'disabled':''}>${glyph('bookmark',19)}${saved?'Saqlangan':'Saqlash'}</button></div>`;
      }
      root.querySelector('.rd-sheet').addEventListener('click',e=>{
        if(ignoreTap){ignoreTap=false;return;}
        if(!e.target.closest('button'))reveal();
      });
      if(mushaf) {
        mushaf.oncontextmenu=e=>{const el=e.target.closest('[data-key]');if(el){e.preventDefault();ignoreTap=true;showVersePanel(el);}};
        mushaf.onpointerdown=e=>{ignoreTap=false;const el=e.target.closest('[data-key]');if(!el)return;downX=e.clientX;downY=e.clientY;holding=true;longTimer=setTimeout(()=>{if(holding){ignoreTap=true;showVersePanel(el);}},500);};
        mushaf.onpointermove=e=>{if(holding&&Math.hypot(e.clientX-downX,e.clientY-downY)>8){holding=false;clearTimeout(longTimer);}};
        mushaf.onpointerup=mushaf.onpointercancel=()=>{holding=false;clearTimeout(longTimer);};
        mushaf.onkeydown=e=>{const el=e.target.closest('[data-key]');if(el&&(e.key==='Enter'||e.key===' ')){e.preventDefault();showVersePanel(el);}};
      }
      function showRail(index){
        if(!railEl)return;
        railEl.classList.add('rd-rail-active');railEl.style.setProperty('--pos',(index/Math.max(1,verses.length-1)*100)+'%');
        railEl.querySelector('span').textContent=target.p?verses[index].key:`${index+1} / ${verses.length}`;
        railEl.setAttribute('aria-valuenow',index+1);clearTimeout(railTimer);if(!dragging)railTimer=setTimeout(()=>railEl.classList.remove('rd-rail-active'),1300);
      }
      if(railEl) {
        const drag=e=>{const box=railEl.getBoundingClientRect();railIndex=Math.max(0,Math.min(verses.length-1,Math.round((e.clientY-box.top)/box.height*(verses.length-1))));showRail(railIndex);go(verses[railIndex],false);};
        railEl.onpointerdown=e=>{dragging=true;railEl.setPointerCapture(e.pointerId);drag(e);};
        railEl.onpointermove=e=>{if(dragging)drag(e);};
        railEl.onpointerup=railEl.onpointercancel=()=>{dragging=false;showRail(railIndex);};
        railEl.onkeydown=e=>{if(['ArrowDown','ArrowUp'].includes(e.key)){e.preventDefault();const i=Math.min(verses.length-1,Math.max(0,verses.indexOf(current)+(e.key==='ArrowDown'?1:-1)));go(verses[i],true);showRail(i);}};
      }
      function track(){
        if(dragging)return;
        clearTimeout(scrollTimer);scrollTimer=setTimeout(()=>{
          if(!root.isConnected)return;
          const line=host===window?1:host.getBoundingClientRect().top+1;
          let lo=0,hi=nodes.length-1;
          while(lo<hi){const mid=(lo+hi)>>1;if(nodes[mid].getBoundingClientRect().bottom<line)lo=mid+1;else hi=mid;}
          if(verses[lo]!==current)position(verses[lo]);showRail(lo);
        },75);
      }
      if(mushaf && !App.get('qori.bookmarkHint',false)){
        const hint=document.createElement('div');hint.className='rd-bookmark-hint';hint.textContent='Oyatni tinglash yoki saqlash uchun uni bosib turing.';root.append(hint);
        App.set('qori.bookmarkHint',true);setTimeout(()=>hint.remove(),5000);
      }
      position(current);barTimer=setTimeout(hideControls,3000);
      host.addEventListener('scroll',track,{passive:true});
      cleanup=()=>{for(const t of [scrollTimer,barTimer,longTimer,railTimer])clearTimeout(t);host.removeEventListener('scroll',track);if(meta)meta.content=oldColor||'';stopAudio();};
      if(target.n)requestAnimationFrame(()=>{if(root.isConnected)go(current,true);});
    } catch {if(viewVersion===token)failed('qori','Qori',()=>reader(target,back),back);}
  }
  function readerCredits() {
    return card('<small>Tarjima · Muhammad Sodiq Muhammad Yusuf</small><a href="https://tanzil.net/">Matn manbasi · Tanzil Project</a><a href="https://qul.tarteel.ai/resources/quran-script/47">Rangli tajvid · QUL</a><a href="https://everyayah.com/">Qiroat · EveryAyah</a>');
  }
  function scrollContainer(el) {
    for(let parent=el.parentElement;parent;parent=parent.parentElement) {
      if (parent!==document.body && /^(auto|scroll)$/.test(getComputedStyle(parent).overflowY)) return parent;
    }
    return window;
  }
  async function qSettings(back,bookmarkTarget) {
    const token=loading('qori','O‘qish sozlamalari',back);
    const preview=(await surah(1)).slice(0,3);
    if (viewVersion!==token) return;
    function draw() {
      const p=qPrefs();if(bookmarkTarget?.layout)p.layout=bookmarkTarget.layout;
      const sample=p.layout==='mushaf'?preview:preview.slice(0,1);
      const colors=[['black','Qora'],['green','Yashil'],['paper','Qog‘oz']];
      const bg=colors.map(([key,label])=>`<button class="rd-color rd-${key}" aria-pressed="${p.background===key}" data-act="background" data-val="${key}">${p.background===key?glyph('check',15):''}${label}</button>`).join('');
      const readerControls=segments('layout','O‘qish ko‘rinishi',[['verse','Oyatma-oyat'],['mushaf','Mushaf']],p.layout)+
        (p.layout==='mushaf'?segments('align','Matnni tekislash',[['right','O‘ngga'],['center','O‘rtaga'],['justify','To‘liq']],p.align)+segments('start','Keyingi oyat',[['continuous','Davomidan'],['newLine','Yangi qatordan']],p.start):'');
      const reciters=[['Alafasy_128kbps','Mishari Alafasiy'],['Husary_128kbps','Mahmud Xalil Husariy']];
      const controls=card(`<strong class="rd-sample-title">Fotiha · ${sample.length===3?'1–3-oyatlar':'1-oyat'}</strong>`+sheet(sample,p,false))+
        card(`<h3>O‘qish foni</h3><div class="rd-colors">${bg}</div>`)+card(readerControls)+
        card(step('Arabcha matn kattaligi',p.size,'size',[24,30,36])+(p.layout==='verse'?check('translation','Tarjimani ko‘rsatish',p.translation)+(p.translation?step('Tarjima kattaligi',p.translationSize,'translationSize',[13,16,20]):''):''),'rd-formgroup')+
        (p.layout==='verse'?card(segments('script','Arabcha yozuv',[['tajwid','Rangli tajvid'],['simple','Imloviy']],p.script)):'')+
        card('<h3>Qiroat</h3>'+reciters.map(([id,label])=>`<label class="rd-check">${esc(label)}<input type="radio" name="reciter" value="${id}" ${p.reciter===id?'checked':''}></label>`).join(''));
      const save=(key,value)=>{if(key==='layout'&&bookmarkTarget)delete bookmarkTarget.layout;App.set('qori.reading',{...App.get('qori.reading',{}),[key]:value});draw();};
      const root=page('qori','qSettings','O‘qish sozlamalari',controls,back,{background:key=>save('background',key),step:key=>{const [prop,n]=key.split(':');save(prop,Number(n));}},{kind:'sheet'});
      root.onchange=e=>{const el=e.target;save(el.name||el.id,el.type==='checkbox'?el.checked:el.value);};
    }
    draw();
  }


  // Xatm dates use the application's Tashkent calendar, including when travelling.
  const uzOffset=5*hour;
  const vDate=(at=Date.now())=>new Date(at+uzOffset).toISOString().slice(0,10);
  const epochDate=key=>Date.parse(key+'T00:00:00Z')-uzOffset;
  const shiftedDay=(key,n)=>vDate(epochDate(key)+n*day);
  const pageLabel=(lo,hi)=>lo===hi?`${lo}-sahifa`:`${lo}–${hi}-sahifalar`;
  const vPlan=()=>App.get('qori.vird',null);
  const vDefaults=()=>({pace:2,sound:true,alerts:true,kind:'fixed',prayer:'Bomdod',offset:0,start:480,end:1320,interval:4});
  function assignment(plan,date) {
    if (date<plan.started || plan.read.length>=604 || plan.read.some(r=>r.date>date || (r.date===date&&r.closed))) return null;
    const n=plan.read.filter(r=>r.date===date).length;
    if (n>=plan.pace) return null;
    return [plan.read.length+1,Math.min(604,plan.read.length+plan.pace-n)];
  }
  const scheduledBefore=(plan,date)=>Math.min(604,plan.anchor.pages+Math.max(0,(epochDate(date)-epochDate(plan.anchor.date))/day)*plan.pace);
  function additional(plan,date) {
    return plan.read.length<604 && plan.read.some(r=>r.date===date) && !assignment(plan,date) ? plan.read.length+1:null;
  }
  function vWindow(plan,date){
    let start;
    if(plan.kind==='prayer'){
      const time=window.PrayerTimes?.time(date,plan.prayer);
      if(!Number.isFinite(time))return [];
      start=time+plan.offset*60000;
    }else start=epochDate(date)+plan.start*60000;
    if(!plan.interval)return [start];
    let end=epochDate(vDate(start))+plan.end*60000;
    if(end<=start)end+=day;
    const times=[];
    for(let at=start;at<end;at+=plan.interval*hour)times.push(at);
    return times;
  }
  let syncGeneration=0;
  async function vSync(){
    const version=++syncGeneration;
    const plan=vPlan(), enabled=App.enabled('qori');
    if (!plan || !enabled || !plan.alerts || plan.read.length>=604) {
      App.notifyPlan('qori',[]); return;
    }
    const now=Date.now(), today=vDate(now);
    const days=Array.from({length:plan.kind==='prayer'?61:4},(_,i)=>shiftedDay(today,i-1)).filter(d=>d>=plan.started);
    if(plan.kind==='prayer') {
      try{await window.PrayerTimes?.ensure(days);}catch{}
      if(version!==syncGeneration)return;
    }
    const alerts=[],repeatingSlots=new Set();
    const tomorrow=assignment(plan,shiftedDay(today,1));
    for(const key of days) {
      for(const at of vWindow(plan,key)) {
        const due=assignment(plan,vDate(at));
        if(at<=now || !due)continue;
        // Daily assignments change only when the user confirms a page or edits the plan.
        // Remind indefinitely at a fixed slot once its assignment matches the next day.
        const repeat=plan.kind==='fixed' && tomorrow && due[0]===tomorrow[0] && due[1]===tomorrow[1];
        const minute=(at+uzOffset)%day/60000;
        if(repeat && repeatingSlots.has(minute))continue;
        if(repeat)repeatingSlots.add(minute);
        alerts.push({id:`vird-${plan.id}-${due[0]}-${due[1]}-${repeat?'slot'+minute:at}`,at,title:'Xatm rejasi',
          body:due[0]===due[1]?`Bugun ${due[0]}-sahifani o‘qing.`:`Bugun ${due[0]}–${due[1]}-sahifalarni o‘qing.`,
          sound:plan.sound,...(repeat?{repeatMs:day}:{})});
      }
    }
    App.notifyPlan('qori',alerts.sort((a,b)=>a.at-b.at).slice(0,96));
  }
  document.addEventListener('prayerchange',()=>{if(vPlan()?.kind==='prayer')vSync();});
  async function pageCaption(lo,hi){
    const idx=await qIndex(), firstS=idx.pages[lo-1][0],endIds=idx.pages[hi-1],lastS=endIds[endIds.length-1];
    const [a,b]=await Promise.all([surah(firstS),surah(lastS)]);
    const first=a.find(v=>v.p===lo), matches=b.filter(v=>v.p===hi), last=matches[matches.length-1];
    const firstName=idx.surahs[firstS-1].name,lastName=idx.surahs[lastS-1].name;
    return firstS===lastS?`${firstName} · ${first.n}${first.n===last.n?'':'–'+last.n}-oyat${first.n===last.n?'':'lar'}`:`${firstName} ${first.n}-oyatidan ${lastName} ${last.n}-oyatigacha`;
  }
  async function vDashboard(month,selectedDate) {
    const plan=vPlan();
    if (!plan) return vSettings('create');
    const today=vDate(), due=assignment(plan,today),extra=additional(plan,today);
    const count=plan.read.length,todayCount=plan.read.filter(r=>r.date===today).length;
    const deficit=Math.max(0,scheduledBefore(plan,today)-count);
    const remaining=604-count;
    const bounds=due || (extra?[extra,extra]:null);
    const token=loading('qori','Xatm rejasi',qMain);
    const caption=bounds?await pageCaption(...bounds):'';
    const tomorrow=assignment(plan,shiftedDay(today,1));
    const nextCaption=!due&&tomorrow?await pageCaption(...tomorrow):'';
    const readStart=count-todayCount+1,finishedCaption=!due&&todayCount?await pageCaption(readStart,count):'';
    if(viewVersion!==token)return;
    const panel=due?card(`<strong class="rd-place">${glyph('book',16)} To‘xtagan joyingiz</strong><h2>${esc(pageLabel(...due))}</h2><span>Reja: kuniga ${plan.pace} sahifa</span>${deficit?'':`<small>${esc(caption)}</small>`}${todayCount?`<b>Bugun ${todayCount}/${plan.pace} sahifa o‘qildi</b>`:''}`,'rd-vird-hero'):
      `<div class="rd-finished"><i>${glyph('check',42)}</i><h2>${count===604?'Xatm tugallandi':'Bugungi vird o‘qildi'}</h2><span>${esc(pageLabel(readStart,count))}</span><small>${esc(finishedCaption)}</small></div>`+
      (tomorrow?card(`<div class="rd-between"><span>Ertaga</span><strong>${esc(pageLabel(...tomorrow))}</strong></div><small>${esc(nextCaption)}</small>`,'rd-next'):'');
    const monthKey=typeof month==='string'&&month?month:today.slice(0,7),first=Date.parse(monthKey+'-01T12:00Z');
    const monthDate=new Date(first),year=monthDate.getUTCFullYear(),m=monthDate.getUTCMonth();
    const monthShift=n=>new Date(Date.UTC(year,m+n,1)).toISOString().slice(0,7);
    const ndays=new Date(Date.UTC(year,m+1,0)).getUTCDate(),leading=(monthDate.getUTCDay()+6)%7;
    const stats=plan.read.reduce((map,r,i)=>{if(r.date.startsWith(monthKey))(map[r.date]??=[]).push(i+1);return map;},{});
    const cells=Array.from({length:Math.ceil((ndays+leading)/7)*7},(_,i)=>{
      const d=i-leading+1;if(d<1||d>ndays)return '<span class="rd-blank"></span>';
      const date=`${monthKey}-${pad(d)}`,n=stats[date]?.length||0;
      return `<button type="button" aria-label="${date}, ${n} sahifa" data-act="date" data-val="${date}" class="${n>=2?'rd-studied':n?'rd-some':''} ${date===today?'rd-today':''}">${d}</button>`;
    });
    const till=shiftedDay(today,Math.ceil(Math.max(0,remaining-(due?due[1]-due[0]+1:0))/plan.pace));
    const calendar=card(`<div class="rd-between rd-monthbar"><h3>Oylik faollik</h3><div>${icon('prev','Oldingi oy','back',null,14)}<span>${esc(months[m]+' '+year)}</span><button aria-label="Keyingi oy" data-act="next" ${monthKey>=today.slice(0,7)?'disabled':''}>${glyph('chevron',14)}</button></div></div>
      <div class="rd-calendar">${['Du','Se','Ch','Pa','Ju','Sh','Ya'].map(s=>`<small>${s}</small>`).join('')}${cells.join('')}</div>
      <small>${Object.keys(stats).length} kun o‘qildi · ${Object.values(stats).flat().length} sahifa</small>`,'rd-activity');
    const summary=card(`<div class="rd-between"><span>O‘qilgan sahifalar</span><b>${count} / 604</b></div><progress value="${count}" max="604"></progress><small>Taxminiy tugash · ${esc(dateLabel(epochDate(till)+12*hour))}</small>`,'rd-progress');
    const behind=card(`<span>${glyph('warning',19)} Rejadan ortda qolish</span><span><b>${Math.ceil(deficit/plan.pace)} kun</b><b>${deficit} sahifa</b></span>`,'rd-deficit');
    const root=page('qori','vird','Xatm rejasi',panel+(deficit?behind:'')+(remaining?summary:'')+calendar+
      (bounds?button('read',due?(todayCount?'Davom etish':'O‘qishni boshlash'):'O‘qishni davom ettirish','','primary rd-docked'):''),qMain,{
      settings:()=>vSettings('edit'),read:()=>reader({p:bounds[0],end:bounds[1],planId:plan.id},vDashboard),
      prev:()=>vDashboard(monthShift(-1)),next:()=>vDashboard(monthShift(1)),date:async(d,b)=>{
        const cal=b.closest('.rd-activity'),existing=cal.querySelector('.rd-calpopup');if(existing){existing.remove();if(existing.dataset.day===d)return;}
        const numbers=stats[d],note=document.createElement('span');note.className='rd-calpopup';note.dataset.day=d;
        if(numbers){const lo=numbers[0],hi=numbers[numbers.length-1];note.innerHTML=`<strong>${esc(await pageCaption(lo,hi))}</strong><br>${esc(pageLabel(lo,hi))}`;}
        else note.textContent='Sahifa o‘qilmagan';
        if(!root.isConnected)return;cal.querySelector('.rd-calpopup')?.remove();cal.append(note);
        const box=cal.getBoundingClientRect(),at=b.getBoundingClientRect();note.style.top=(at.top-box.top-note.offsetHeight-3)+'px';
        note.style.left=Math.max(2,Math.min(box.width-note.offsetWidth-2,at.left-box.left+at.width/2-note.offsetWidth/2))+'px';
      }
    },{tools:[['settings','Reja sozlamalari','sliders']],dock:'.rd-docked'});
    root.addEventListener('click',e=>{if(!e.target.closest('[data-act=date]'))root.querySelector('.rd-calpopup')?.remove();});
  }
  function confirmVirdPage(target){
    const plan=vPlan(), today=vDate();
    if(!plan || plan.id!==target.planId || (assignment(plan,today)?.[0]!==target.p && additional(plan,today)!==target.p)) {
      App.toast('Reja o‘zgargan. Bugungi virdni qayta oching.');return vDashboard();
    }
    const n=plan.read.filter(r=>r.date===today).length+1;
    plan.read.push({date:today,closed:n>=plan.pace || target.p===604});
    App.set('qori.vird',plan);vSync();
    if(target.p<target.end && assignment(plan,today)?.[0]===target.p+1) return reader({...target,p:target.p+1},vDashboard);
    return vDashboard();
  }
  function vSettings(mode) {
    const old=vPlan(); if(mode==='edit'&&!old)return vSettings('create');
    const draft=mode==='edit'?{...old}:vDefaults();
    const back=mode==='edit'?vDashboard:mode==='replace'?()=>vSettings('edit'):qMain;
    let openClock='';
    const clockRow=(key,title)=>!window.PrayerTimes?.wheel?timeField('rd-'+key,title,draft[key]):
      `<button class="rd-formrow rd-clock-row" data-act="clock" data-val="${key}" aria-expanded="${openClock===key}"><span>${esc(title)}</span><span class="rd-clock-value" id="rd-clock-${key}">${formatTime(draft[key])}</span></button>`+
      (openClock===key?'<div class="pr-wheels rd-wheels"><div class="pr-wheel" id="rd-wheel-hour"></div><b>:</b><div class="pr-wheel" id="rd-wheel-minute"></div></div>':'');
    function draw(){
      const remaining=604-(mode==='edit'?old.read.length:0);
      const preview=()=>Number.isInteger(draft.pace)&&draft.pace>=1&&draft.pace<=604?(remaining?`${Math.ceil(remaining/draft.pace)} kunda xatm qilasiz`:'Xatm tugallandi'):'1 dan 604 gacha sahifa sonini kiriting.';
      const caption=()=>{
        const times=vWindow(draft,vDate()).map(at=>new Date(at+uzOffset).toISOString().slice(11,16));
        if(!times.length)return 'Bugungi namoz vaqti mavjud emas.';
        const list=times.length>1?times.slice(0,-1).join(', ')+' va '+times[times.length-1]:times[0];
        return `Vird o‘qilmasa, ${list} da xabar keladi.`;
      };
      let schedule='';
      if(draft.alerts) {
        const clock=draft.kind==='fixed'?clockRow('start','Birinchi eslatma'):
          select('rd-prayer','Namoz',['Bomdod','Peshin','Asr','Shom','Xufton'].map(n=>[n,n]),draft.prayer)+
          segments('rd-sign','Eslatish vaqti',[['before','Oldin'],['after','Keyin']],draft.before||draft.offset<0?'before':'after','rd-no-legend')+
          `<div class="rd-step rd-formrow"><span>${Math.abs(draft.offset)} daqiqa</span><span class="rd-step-buttons"><button data-act="offset" data-val="-5" aria-label="Besh daqiqa kamaytirish" ${draft.offset===0?'disabled':''}>−</button><button data-act="offset" data-val="5" aria-label="Besh daqiqa qo‘shish" ${Math.abs(draft.offset)>=180?'disabled':''}>+</button></span></div>`;
        schedule=section('',segments('rd-kind','Eslatma vaqti',[['fixed','Aniq vaqt'],['prayer','Namozga bog‘lash']],draft.kind)+clock+
          select('rd-interval','Qayta eslatish',[[0,'Kuniga bir marta'],...intervals],draft.interval)+(draft.interval?clockRow('end','Shu vaqtgacha takrorlash'):''),caption());
      }
      const paceRow=`<div class="rd-formrow rd-pace"><label for="rd-pace">Kunlik sahifalar</label><div><button data-act="pace" data-val="-1" aria-label="Sahifalar sonini kamaytirish">−</button><input id="rd-pace" type="number" min="1" max="604" value="${Number.isInteger(draft.pace)?draft.pace:''}" inputmode="numeric"><button data-act="pace" data-val="1" aria-label="Sahifalar sonini oshirish">+</button></div></div>`;
      const valid=()=>Number.isInteger(draft.pace)&&draft.pace>=1&&draft.pace<=604;
      const summary=()=>valid()?`${remaining}${old&&mode==='edit'&&old.read.length?' sahifa qoldi':' sahifa'} · Kuniga ${draft.pace} sahifadan`:'1 dan 604 gacha sahifa sonini kiriting.';
      const paceCard=section('',paceRow+`<div class="rd-duration"><b id="rd-pace-label">${esc(preview())}</b><small id="rd-pace-summary">${esc(summary())}</small></div>`);
      const perms=notificationHelp();
      if(draft.alerts && perms)schedule=schedule.replace('</section>', '<div class="rd-permit-footer">'+perms+'</div></section>');
      const root=page('qori','vSettings',mode==='replace'?'Yangi xatm':'Xatm rejasi',paceCard+
        section('',check('rd-alerts','Vird uchun bildirishnoma',draft.alerts)+(draft.alerts?check('rd-sound','Bildirishnoma ovozi',draft.sound,draft.sound?'Telefonning standart signali':'Xabar ovozsiz keladi.') : ''))+schedule+
        (mode==='edit'?section('',button('replace','Yangi xatm boshlash','','rd-replace'),'Yangi xatm hozirgi reja o‘rniga boshlanadi.'):button('save','Xatmni boshlash','','primary rd-docked')),back,{
          save,clock:key=>{openClock=openClock===key?'':key;draw();},
          offset:delta=>{draft.offset=Math.max(0,Math.min(180,Math.abs(draft.offset)+Number(delta)))*(draft.before||draft.offset<0?-1:1);draw();},
          replace:()=>vSettings('replace'),permit:()=>App.requestNotifications?.(),pace:d=>{draft.pace=Math.min(604,Math.max(1,(Number(draft.pace)||0)+Number(d)));draw();}
        },mode==='edit'?{kind:'sheet',tools:[['save','Saqlash',null,'Saqlash']]}:{dock:'.rd-docked'});
      if($('rd-wheel-hour')) {
        const update=(part,num)=>{
          draft[openClock]=part==='hour'?num*60+draft[openClock]%60:Math.floor(draft[openClock]/60)*60+num;
          $('rd-clock-'+openClock).textContent=formatTime(draft[openClock]);
          root.querySelector('.rd-section:has(.rd-wheels)>small').textContent=caption();
        };
        window.PrayerTimes.wheel($('rd-wheel-hour'),'Soat',24,Math.floor(draft[openClock]/60),n=>update('hour',n));
        window.PrayerTimes.wheel($('rd-wheel-minute'),'Daqiqa',60,draft[openClock]%60,n=>update('minute',n));
      }
      $('rd-pace').oninput=e=>{draft.pace=e.target.value===''?NaN:Number(e.target.value);$('rd-pace-label').textContent=preview();$('rd-pace-summary').textContent=summary();};
      root.onchange=e=>{
        const input=e.target;
        switch(input.name||input.id) {
          case 'rd-pace':return;
          case 'rd-alerts':draft.alerts=input.checked;openClock='';break;
          case 'rd-sound':draft.sound=input.checked;break;
          case 'rd-kind':draft.kind=input.value;openClock='';break;
          case 'rd-prayer':draft.prayer=input.value;break;
          case 'rd-sign':draft.before=input.value==='before';draft.offset=Math.abs(draft.offset)*(draft.before?-1:1);break;
          case 'rd-start':if(input.value)draft.start=parseTime(input.value);break;
          case 'rd-end':if(input.value)draft.end=parseTime(input.value);break;
          case 'rd-interval':draft.interval=Number(input.value);if(!draft.interval&&openClock==='end')openClock='';break;
        }
        draw();
      };
    }
    function save(confirmed=false) {
      if(!Number.isInteger(draft.pace)||draft.pace<1||draft.pace>604)return App.toast('1 dan 604 gacha sahifa sonini kiriting.');
      if(mode==='replace' && confirmed!==true) {
        const alert=document.createElement('dialog');alert.className='rd-dialog rd-confirm-dialog';
        alert.innerHTML=`<h3>Hozirgi xatm o‘chirilsinmi?</h3><p>Bu xatmda ${old.read.length} sahifa o‘qigansiz. Tasdiqlasangiz, hozirgi reja va o‘qish natijangiz o‘chadi. Ularni tiklab bo‘lmaydi. Yangi xatm 1-sahifadan boshlanadi.</p>`+button('confirm','Natijani o‘chirib, yangidan boshlash')+button('cancel','Bekor qilish');
        $('rd-root').append(alert);alert.showModal();alert.onclose=()=>alert.remove();
        alert.querySelector('[data-act=confirm]').onclick=()=>{alert.close();save(true);};alert.querySelector('[data-act=cancel]').onclick=()=>alert.close();return;
      }
      const current=vPlan(),today=vDate();if(current?.id!==old?.id)return vDashboard();
      const plan=mode==='edit'?{...current,...draft,read:current.read}:{
        ...draft,id:Date.now().toString(36),started:today,read:[],anchor:{date:today,pages:0}};
      if(mode==='edit' && plan.pace!==current.pace)plan.anchor={date:today,pages:scheduledBefore(current,today)};
      delete plan.before;
      App.set('qori.vird',plan);vSync();if(plan.alerts && !App.permissions?.().notifications)App.requestNotifications?.();return vDashboard();
    }
    draw();
  }
  async function qOpen(id) {
    const plan=vPlan();
    if (id?.startsWith('vird-') && plan) {
      const [,planId,lo,hi]=id.split('-');
      const due=assignment(plan,vDate());
      if(plan.id===planId && due && due[0]===Number(lo) && due[1]===Number(hi))return reader({p:due[0],end:due[1],planId},vDashboard);
    }
    return id?.startsWith('vird')? vDashboard():qMain();
  }


  const nDefaults=()=>({hours:4,start:480,end:1320,books:[],alerts:true,sound:true});
  const nState=()=>App.get('nasihat.queue',{prefs:nDefaults(),items:[],used:[],saved:[],next:null,paused:false,disabled:false,zone:null});
  const nBookData=new Map(),corpora=new Map();
  const installed=()=>App.get('nasihat.installed',[]);
  const installedBook=id=>installed().find(b=>b.id===id);
  const localCatalog=()=>memo(nBookData,'local',()=>jsonAsset(bookPath+'catalog.json'));
  async function catalog(){return App.get('nasihat.catalog',null)||await localCatalog();}
  function validCatalog(entries) {
    const id=/^[a-z0-9_-]{1,200}$/,pdf=/^[a-z0-9_-]{1,200}\.pdf$/,json=/^[a-z0-9_-]{1,200}\.json$/;
    return Array.isArray(entries) && new Set(entries.map(b=>b.id)).size===entries.length &&
      entries.every(b=>id.test(b.id) && pdf.test(b.pdf) && json.test(b.corpus) && b.corpus!=='catalog.json' && ['title','author','translator','description'].every(k=>typeof b[k]==='string') && b.title.trim());
  }
  let downloadDb;
  async function bookStorage(mode,action) {
    if(!downloadDb) {
      downloadDb=new Promise((resolve,reject)=>{
        const req=indexedDB.open('nasihat.books',1);
        req.onupgradeneeded=()=>req.result.createObjectStore('corpus');
        req.onsuccess=()=>resolve(req.result);
        req.onerror=()=>reject(req.error);
      }).catch(e=>{downloadDb=null;throw e;});
    }
    const db=await downloadDb;
    return new Promise((resolve,reject)=>{
      const tx=db.transaction('corpus',mode);
      const request=action(tx.objectStore('corpus'));
      tx.oncomplete=()=>resolve(request.result);
      tx.onabort=()=>reject(tx.error || new Error('Kitob saqlanmadi.'));
    });
  }
  const isBundled=async book=>(await localCatalog()).some(b=>b.id===book.id && b.pdf===book.pdf && b.corpus===book.corpus);
  const pdfLocation=async book=>(await isBundled(book)?bookPath:remoteBooks)+book.pdf;
  const hadithNumber=p=>/^[1-9]\d*(\/[1-9]\d*)?$/.test(p.reference)?Number(p.reference.split('/')[0]):null;
  function validatePassages(passages) {
    if(!Array.isArray(passages)||!passages.length || passages.some(p=>typeof p.id!=='string'||!p.id || typeof p.text!=='string'||!p.text.trim()||
      !Number.isInteger(p.page_start)||!Number.isInteger(p.page_end)||p.page_start<=0||p.page_end<p.page_start) || new Set(passages.map(p=>p.id)).size!==passages.length)throw new Error('Kitob matnini tekshirib bo‘lmadi.');
  }
  async function parseCorpus(book,source) {
    let passages=source?.passages;
    validatePassages(passages);
    if(book.id==='al-jomi-as-sahih-1' && !passages.every(p=>p.kind==='chapter')) {
      const index=await jsonAsset('content/ios/bukhari-chapters.json');
      const reports=new Map(passages.map(p=>[p.id,p]));
      passages=index.map((entry,i)=>{
        const paragraphs=entry.parts.map(part=>{
          if(!part.startsWith('bux1-'))return part;
          const report=reports.get(part);if(!report)throw new Error('Bob matni to‘liq emas.'); reports.delete(part);return report.text;
        });
        return {id:`bux1-chapter-${i+1}`,chapter:entry.chapter,kind:'chapter',reference:'',text:paragraphs.join('\n\n'),page_start:entry.page_start,page_end:entry.page_end};
      });
      if(reports.size)throw new Error('Kitob boblarini tekshirib bo‘lmadi.');
    }
    const usesKind=passages.some(p=>p.kind);
    const hadiths=passages.map((p,i)=>({p,i,order:hadithNumber(p)??(p.chapter && (!usesKind || ['narration','chapter'].includes(p.kind))?i+1:null)}))
      .filter(r=>r.order!==null).sort((a,b)=>a.order-b.order||a.i-b.i).map(r=>r.p);
    return {hadiths,byId:new Map(passages.map(p=>[p.id,p]))};
  }
  function loadBook(book){
    return memo(corpora,book.id,async()=>{
      const data=await isBundled(book)?await jsonAsset(bookPath+book.corpus):await bookStorage('readonly',s=>s.get(book.id));
      return parseCorpus(book,data);
    });
  }
  const downloading=new Set();
  async function installBook(book) {
    if(downloading.has(book.id)||installedBook(book.id))return;
    downloading.add(book.id);
    try {
      if(await isBundled(book))await loadBook(book);
      else {
        const data=JSON.parse(await App.remote(remoteBooks+book.corpus));
        const parsed=await parseCorpus(book,data);
        await App.cachePdf(remoteBooks+book.pdf);
        await bookStorage('readwrite',s=>s.put(data,book.id));
        corpora.set(book.id,Promise.resolve(parsed));
      }
      const existing=installed();
      if(!existing.some(b=>b.id===book.id))App.set('nasihat.installed',[...existing,book]);
    }finally{downloading.delete(book.id);}
  }
  const dueNow=(item,now)=>Boolean(item.active)||item.due<=now;
  const unread=(state,now)=>state.items.filter(it=>!it.read && dueNow(it,now));
  const availableAt=(ms,p)=>{
    const t=new Date(ms),minute=t.getHours()*60+t.getMinutes();
    return p.start===p.end || (p.start<p.end ? minute>=p.start && minute<p.end : minute>=p.start || minute<p.end);
  };
  function nextAllowed(ms,p){
    if(availableAt(ms,p))return ms;
    const t=new Date(ms); t.setHours(Math.floor(p.start/60),p.start%60,0,0);
    if(+t<ms)t.setDate(t.getDate()+1);
    // The start can fall in a skipped DST hour.
    for(let i=0;i<3 && !availableAt(+t,p);i++){t.setDate(t.getDate()+1);t.setHours(Math.floor(p.start/60),p.start%60,0,0);}
    return +t;
  }
  const adviceKey=it=>it.book+'/'+it.passage;
  function activate(state,now){
    for(const it of state.items)if(!it.active && it.due<=now)it.active=true;
    if(unread(state,now).length>=3)state.paused=true;
  }
  function releaseFuture(state,now) {
    const removed=new Set(state.items.filter(it=>!it.read&&!dueNow(it,now)).map(adviceKey));
    state.items=state.items.filter(it=>it.read||dueNow(it,now));
    state.used=state.used.filter(key=>!removed.has(key));
  }
  function reconcile(state,now,books,library){
    const p=state.prefs, interval=p.hours*hour, zone=Intl.DateTimeFormat().resolvedOptions().timeZone;
    activate(state,now);
    if(state.zone && state.zone!==zone){releaseFuture(state,now);state.next=nextAllowed(now+interval,p);}
    state.zone=zone;
    if(state.paused)return;
    const selected=books.filter(b=>p.books.includes(b.id)&&library.get(b.id)?.hadiths.length);
    if(!selected.length)return;
    const used=new Set(state.used);
    let pending=state.items.filter(it=>!it.read).length;
    function pick() {
      const last=state.items.length?state.items[state.items.length-1].book:null;
      const start=selected.findIndex(b=>b.id===last)+1;
      for(let i=0;i<selected.length;i++){
        const book=selected[(start+i)%selected.length];
        const passage=library.get(book.id).hadiths.find(a=>!used.has(book.id+'/'+a.id));
        if(passage)return {book:book.id,passage:passage.id};
      }
    }
    while(pending<3) {
      let entry=pick();
      if(!entry) {
        if(pending)break;
        state.next=Math.max(state.next||now,now+interval);
        for(const book of selected)for(const a of library.get(book.id).hadiths)used.delete(book.id+'/'+a.id);
        entry=pick(); if(!entry)break;
      }
      const due=nextAllowed(state.next??now,p);
      const number=(state.items[state.items.length-1]?.number||0)+1;
      const id=number+'-'+Math.random().toString(36).slice(2,10);
      state.items.push({...entry,number,id,due,active:due<=now,read:null});
      used.add(adviceKey(entry)); state.next=nextAllowed(due+interval,p);pending++;
    }
    state.used=[...used];activate(state,now);
  }
  let serial=Promise.resolve(),alarmTimer;
  function nSync(mutate) {
    const work=serial.then(async()=>{
      const books=installed(), library=new Map(await Promise.all(books.map(async b=>[b.id,await loadBook(b)])));
      const state=nState(),prev=JSON.stringify(state),now=Date.now();
      activate(state,now);
      if(!App.enabled('nasihat')) {
        if(!state.disabled){releaseFuture(state,now);state.disabled=true;state.next=null;}
      }else{
        if(state.disabled){state.disabled=false;state.next=nextAllowed(now+state.prefs.hours*hour,state.prefs);}
        if(typeof mutate==='function')mutate(state,now);
        // Catalog order controls alternation independently of the installation order.
        const order=await catalog();
        const sorted=[...books].sort((a,b)=>order.findIndex(x=>x.id===a.id)-order.findIndex(x=>x.id===b.id));
        reconcile(state,now,sorted,library);
      }
      if(prev!==JSON.stringify(state))App.set('nasihat.queue',state);
      const future=state.items.filter(it=>!it.read&&!dueNow(it,now));
      const rows=!state.disabled && !state.paused && state.prefs.alerts?future.map(it=>{
        const text=library.get(it.book)?.byId.get(it.passage)?.text||'';
        return {id:'advice-'+it.id,at:it.due,title:books.find(b=>b.id===it.book)?.title||'Nasihat',body:text.length>220?text.slice(0,220)+'…':text,sound:state.prefs.sound};
      }):[];
      App.notifyPlan('nasihat',rows);
      function snapshot(at,until) {
        const delivered=state.items.filter(it=>dueNow(it,at)).sort((a,b)=>b.due-a.due||b.number-a.number);
        const items=delivered.slice(0,3).map(it=>({title:books.find(b=>b.id===it.book)?.title||'Nasihat',
          text:(library.get(it.book)?.byId.get(it.passage)?.text||'').slice(0,300),at:it.due}));
        return {until,title:items[0]?.title||'Nasihat',body:items[0]?.text||'Yangi nasihat yo‘q',
          unreadCount:delivered.filter(it=>!it.read).length,items};
      }
      const instants=[now,...future.map(it=>it.due).sort((a,b)=>a-b)];
      const timeline=instants.map((at,i)=>snapshot(at,instants[i+1]??Date.UTC(2099,0,1)));
      App.widget('nasihat',timeline[0].title,timeline[0].body);
      App.widgetTimeline?.('nasihat',state.disabled?[]:timeline);
      clearTimeout(alarmTimer);
      if(!state.disabled && future.length)alarmTimer=setTimeout(async()=>{
        try{await nSync();if(App.active==='nasihat'&&currentView==='nHome')await nMain();}catch{}
      },Math.min(2147483647,Math.max(100,Math.min(...future.map(it=>it.due))-Date.now()+30)));
      return {state,books,library};
    });
    serial=work.catch(()=>{});return work;
  }
  async function changePrefs(prefs) {
    return nSync((state,now)=>{
      const old=state.prefs;
      if(old.hours!==prefs.hours || old.start!==prefs.start || old.end!==prefs.end || old.books.slice().sort().join('/')!==prefs.books.slice().sort().join('/')) {
        releaseFuture(state,now);
        state.next=nextAllowed(state.items.length?now+prefs.hours*hour:now,prefs);
      }
      state.prefs=prefs;
    });
  }
  function markRead(id){
    return nSync((state,now)=>{
      const it=state.items.find(it=>it.id===id);
      if(!it || it.read || !dueNow(it,now))return;
      it.read=now;
      if(state.paused && !unread(state,now).length){state.paused=false;state.next=nextAllowed(now+state.prefs.hours*hour,state.prefs);}
    });
  }
  function lookup(ctx,it){return {book:ctx.books.find(b=>b.id===it.book),passage:ctx.library.get(it.book)?.byId.get(it.passage)};}
  const rangeLabel=p=>p.page_start===p.page_end?String(p.page_start):p.page_start+'–'+p.page_end;
  const citation=p=>`${p.chapter || 'Hadis raqami: '+p.reference} · PDF sahifasi: ${rangeLabel(p)}`;
  function shareAdvice(book,p) {
    const source=[book.title];if(hadithNumber(p))source.push(`${p.reference}-hadis`);
    if(p.chapter)source.push(p.chapter);source.push('PDF sahifasi: '+rangeLabel(p));
    App.share(p.text+'\n\n'+source.join(' · '));
  }
  function adviceCard(ctx,it,showRemove=false){
    const {book,passage:p}=lookup(ctx,it),saved=ctx.state.saved.some(s=>adviceKey(s)===adviceKey(it));
    if (!book||!p)return card('Nasihat topilmadi.');
    const remove=saved&&showRemove;
    return card((p.kind==='chapter'?`<h3>${esc(p.chapter)}</h3>`:'')+`<p class="rd-advice" dir="auto">${esc(p.text)}</p><hr>
      <div class="rd-citation"><strong>${glyph('book',19)}${esc(book.title)}</strong><span>${esc(book.author)}</span><small>${esc(p.kind==='chapter'?'PDF sahifasi: '+rangeLabel(p):citation(p))}</small>${labeled('pdf','Manbani ochish','external','','rd-source')}</div>
      <div class="rd-card-actions"><div>${labeled('bookmark',remove?'Olib tashlash':saved?'Saqlangan':'Saqlash',remove?'trash':'bookmark')}${labeled('share','Ulashish','share')}</div>
      ${it.id&&!it.read?labeled('mark','O‘qidim','check','','primary'):''}</div>`,'rd-advice-card');
  }
  function cardActions(ctx,it,afterRead,afterRemove){
    const {book,passage}=lookup(ctx,it);
    return {
      pdf:async()=>App.pdf(await pdfLocation(book),passage.page_start,book.title),share:()=>shareAdvice(book,passage),
      bookmark:async(_,b)=>{
        let removed=false;b.disabled=true;
        await nSync(state=>{
          removed=state.saved.some(s=>adviceKey(s)===adviceKey(it));
          state.saved=removed?state.saved.filter(s=>adviceKey(s)!==adviceKey(it)):[{book:it.book,passage:it.passage},...state.saved];
        });
        if(!b.isConnected)return;
        if(removed&&afterRemove)return afterRemove();
        b.disabled=false;b.querySelector('span').textContent=removed?'Saqlash':'Saqlangan';
      },
      mark:async(_,b)=>{b.disabled=true;await markRead(it.id);if(b.isConnected)return afterRead();}
    };
  }
  async function nMain() {
    const token=loading('nasihat','Nasihat');
    try {
      const ctx=await nSync();
      if(token!==viewVersion)return;
      const {state,books}=ctx,now=Date.now(),items=unread(state,now), latest=items[items.length-1];
      const future=state.items.filter(it=>!it.read&&!dueNow(it,now)).map(it=>it.due);
      let mainCard;
      if(latest) {
        const warning=state.paused?`<div class="rd-pause">${glyph('warning',17)}<span>Sizda o‘qilmagan nasihatlar bor. Hammasini o‘qib tasdiqlamaguningizcha yangi nasihat kelmaydi.</span></div>`:'';
        mainCard=card(warning+link('unread',`O‘qilmaganlar · ${items.length}`),'rd-notice'+(state.paused?' paused':''));
      }else if(books.some(b=>state.prefs.books.includes(b.id))) {
        mainCard=card(`<i>${glyph('book',25)}</i><h2>Yangi nasihat hali kelmadi</h2>`+
          (future.length?`<p>${glyph('clock',16)} Keyingi nasihat: ${esc(dateLabel(Math.min(...future),true,false))}</p>`:''),'rd-wait');
      }else {
        mainCard=card(glyph('books',42)+'<h3>Nasihat manbasini tanlang</h3><p>'+(books.length?'Yuklab olingan kitoblardan birini nasihat uchun belgilang.':'Nasihat olish uchun avval manbalardan kitob yuklab oling.')+'</p>'+
          button(books.length?'settings':'catalog',books.length?'Manbani tanlash':'Manbalarni ochish','','primary'),'rd-choose');
      }
      const history=`<button data-act="history" class="card rd-history">${glyph('history',20)}<b>O‘qilgan nasihatlar</b><span>${state.items.filter(it=>it.read).length}</span>${glyph('chevron',13)}</button>`;
      page('nasihat','nHome','Nasihat',mainCard+history+(latest?adviceCard(ctx,latest):'')+(state.prefs.alerts && App.permissions && !App.permissions().notifications?labeled('settings','Nasihat bildirishnomalariga ruxsat bering.','bell','','rd-permission'):''),undefined,{
        settings:()=>nSettings(nMain),catalog:()=>nCatalog(nMain),saved:()=>nList('saved'),history:()=>nList('history'),unread:()=>nList('unread'),
        ...(latest?cardActions(ctx,latest,nMain):{})
      },{tools:[['catalog','Manbalarni tanlash','books'],['saved','Saqlangan nasihatlar','bookmark'],['settings','Nasihat sozlamalari','sliders']]});
    }catch{if(token===viewVersion)failed('nasihat','Nasihat',nMain);}
  }
  async function nDetail(ref,back,saved=false) {
    const token=loading('nasihat','Nasihat',back),ctx=await nSync();
    if(viewVersion!==token)return;
    const it=saved?ctx.state.saved.find(it=>adviceKey(it)===ref):ctx.state.items.find(it=>it.id===ref&&dueNow(it,Date.now()));
    if(!it)return back();
    page('nasihat','nDetail','Nasihat',(it.id?`<small class="muted">${it.number}-nasihat · ${it.read?'O‘qilgan':'O‘qilmagan'}</small>`:'')+adviceCard(ctx,it,saved),back,
      cardActions(ctx,it,back,saved?back:null));
  }
  async function nList(mode,filter='') {
    const title={unread:'O‘qilmaganlar',saved:'Saqlanganlar',history:'O‘qilgan nasihatlar'}[mode];
    const token=loading('nasihat',title,nMain),ctx=await nSync();
    if(viewVersion!==token)return;
    const {state}=ctx;
    const entries=mode==='saved'?state.saved:mode==='history'?state.items.filter(it=>it.read).sort((a,b)=>b.read-a.read||b.number-a.number):unread(state,Date.now());
    const sources=ctx.books.filter(b=>entries.some(it=>it.book===b.id)).sort((a,b)=>a.title.localeCompare(b.title));
    if(!sources.some(b=>b.id===filter))filter='';
    const visible=filter?entries.filter(it=>it.book===filter):entries;
    const options=mode!=='unread'&&sources.length?section('',select('rd-filter','Manba',[['','Barcha manbalar'],...sources.map(b=>[b.id,b.title])],filter)):'';
    function row(it) {
      const i=visible.indexOf(it),{book,passage:p}=lookup(ctx,it);if(!p||!book)return '';
      const excerpt=`<span class="rd-excerpt" dir="auto">${esc(p.text.slice(0,400))}</span>`;
      if(mode==='unread')return `<div class="rd-unread-row"><button data-act="read" data-val="${i}" class="card"><span><strong>${it.number}-nasihat</strong>${glyph('chevron',13)}</span><small>${esc(book.title)}</small>${excerpt}</button>${icon('share','Ulashish','share',i,19)}</div>`;
      return `<button class="rd-menuitem rd-history-item" data-act="read" data-val="${i}"><span>${excerpt}${mode==='history'&&!filter?`<small>${esc(book.title)}</small>`:''}<small>${esc(mode==='history'?dateLabel(it.read,true):'PDF sahifasi: '+rangeLabel(p))}</small></span>${glyph('chevron',13)}</button>`;
    }
    let rows=mode==='saved'?sources.filter(b=>!filter||b.id===filter).map(b=>section(b.title,visible.filter(it=>it.book===b.id).map(row).join(''))).join(''):visible.map(row).join('');
    if(mode==='history'&&rows)rows=card(rows,'rd-formgroup');
    if(!rows)rows=card(mode==='saved'?`${glyph('bookmark',34)}<h3>Saqlangan nasihatlar yo‘q</h3><small>Yoqtirgan nasihatingizdagi «Saqlash» tugmasini bosing.</small>`:mode==='history'?`${glyph('clock',21)} Hozircha o‘qilgan nasihatlar yo‘q`:`${glyph('check',22)} Yangi nasihat hali kelmadi`,'rd-empty');
    page('nasihat','nList',title,options+rows,nMain,{
      read:i=>nDetail(mode==='saved'?adviceKey(visible[i]):visible[i].id,()=>nList(mode,filter),mode==='saved'),
      share:i=>{const {book,passage}=lookup(ctx,visible[i]);shareAdvice(book,passage);}
    });
    if(options)$('rd-filter').onchange=e=>nList(mode,e.target.value);
  }


  let refreshCatalogTask;
  function refreshCatalog() {
    if(refreshCatalogTask)return refreshCatalogTask;
    refreshCatalogTask=(async()=>{
      const online=JSON.parse(await App.remote(remoteBooks+'catalog.json'));
      if(!validCatalog(online))throw new Error('Katalogni tekshirib bo‘lmadi.');
      const local=installed();
      const merged=[...online.map(b=>local.find(it=>it.id===b.id)||b),...local.filter(b=>!online.some(it=>it.id===b.id))];
      App.set('nasihat.catalog',merged);
      return merged;
    })().finally(()=>{refreshCatalogTask=null;});
    return refreshCatalogTask;
  }
  const coverFiles={'riyozus-solihiyn':'riyozus-solihiyn.png','al-jomi-as-sahih-1':'al-jomi-as-sahih-1.png'};
  const closedBook='<svg height="38" width="38" viewBox="0 0 32 40" fill="none" stroke="currentColor" stroke-width="2.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M25.6 3H6.7a3 3 0 0 0-3 3v26.1m23.1-1.6V5.3A2.3 2.3 0 0 0 24.5 3M9 3v27.5m18 0H7.3a3.6 3.6 0 0 0 0 7.2h20m-2.8-7.2v6.2"/></svg>';
  const cover=book=>`<span aria-hidden="true" class="rd-cover">${installedBook(book.id)&&coverFiles[book.id]?`<img alt="" src="reading-covers/${coverFiles[book.id]}">`:closedBook}</span>`;
  function installControl(book,fromSettings) {
    if(downloading.has(book.id))return '<span class="rd-downloading"><i class="rd-spinner"></i> Yuklanmoqda…</span>';
    if(installedBook(book.id))return `<span class="rd-installed">${glyph('check',15)} Yuklab olingan</span>${fromSettings?'':button('settings','Nasihat uchun tanlash',book.id,'rd-secondary')}`;
    return labeled('install','Yuklab olish','download',book.id,'primary');
  }
  async function nCatalog(back,fromSettings=false){
    const token=loading('nasihat','Manbalar',back);
    let books=await catalog();
    if(viewVersion!==token)return;
    const root=page('nasihat','nCatalog','Manbalar',search('Kitob izlash')+`<div id="rd-catalog-status" role="status"></div><div class="rd-panel" id="rd-found"></div>`,back,{
      clearSearch,refresh:loadOnline,about:id=>nBook(books.find(b=>b.id===id),()=>nCatalog(back,fromSettings),fromSettings),
      install:async(id,b)=>{b.disabled=true;b.textContent='Yuklanmoqda…';try{await installBook(books.find(b=>b.id===id));}finally{if(root.isConnected)list();}},
      settings:()=>nSettings(()=>nCatalog(back,fromSettings))
    });
    let pullY=null;
    root.addEventListener('touchstart',e=>{pullY=$('main').scrollTop===0?e.touches[0].clientY:null;},{passive:true});
    root.addEventListener('touchend',e=>{if(pullY!==null && e.changedTouches[0].clientY-pullY>70)loadOnline();pullY=null;},{passive:true});
    function list(){
      const word=$('rd-search').value.trim().toLocaleLowerCase();
      const found=books.filter(b=>(b.title+' '+b.author).toLocaleLowerCase().includes(word));
      $('rd-found').innerHTML=found.map(b=>card(`<button type="button" class="rd-book-summary" data-act="about" data-val="${esc(b.id)}">${cover(b)}<span><strong>${esc(b.title)}</strong><small>${esc(b.author)}</small><span>${glyph('info',15)} Kitob haqida</span></span></button>`+installControl(b,fromSettings),'rd-catalog-card')).join('') || (word?emptySearch('Kitob topilmadi'):'<small>Katalogda hozircha kitob yo‘q.</small>');
    }
    async function loadOnline() {
      try{const result=await refreshCatalog();if(root.isConnected){books=result;$('rd-catalog-status').textContent='';list();}}
      catch{if(root.isConnected)$('rd-catalog-status').textContent='Katalog yangilanmadi. Saqlangan katalog ko‘rsatilmoqda.';}
    }
    $('rd-search').oninput=list;list();loadOnline();
  }
  function nBook(book,back,fromSettings) {
    const front=installedBook(book.id)?`<button class="rd-cover-link" data-act="pdf" aria-label="Kitobni ochish">${cover(book)}</button>`:cover(book);
    const root=page('nasihat','nBook','Kitob haqida',`<div class="rd-book-detail"><div>${front}<span><h2>${esc(book.title)}</h2><p>${esc(book.author)}</p><small>Tarjima: ${esc(book.translator)}</small></span></div><p>${esc(book.description)}</p>${installControl(book,fromSettings)}</div>`,back,{
      install:async(_,b)=>{b.disabled=true;b.textContent='Yuklanmoqda…';try{await installBook(book);}finally{if(root.isConnected)nBook(book,back,fromSettings);}},
      pdf:async()=>App.pdf(await pdfLocation(book),1,book.title),settings:()=>nSettings(()=>nBook(book,back,fromSettings))
    },{kind:'sheet'});
  }
  function notificationHelp(){
    if(!App.permissions || App.permissions().notifications)return '';
    return button('permit','Bildirishnomalarga ruxsat berish');
  }
  function nSettings(back,draft) {
    const p=draft||{...nState().prefs,books:[...nState().prefs.books]};
    const books=installed();
    const footer=p.start===p.end?'Nasihatlar sutka davomida keladi.':p.start>p.end?'Oraliq keyingi kuni tugaydi.':'';
    const root=page('nasihat','nSettings','Nasihat sozlamalari',
      section('Nasihat jadvali',select('rd-hours','Takrorlanishi',intervals,p.hours)+timeField('rd-start','Boshlanishi',p.start)+timeField('rd-end','Tugashi',p.end),footer)+
      section('Bildirishnomalar',check('rd-alerts','Bildirishnoma yuborish',p.alerts)+(p.alerts?check('rd-sound','Ovoz',p.sound)+notificationHelp():''),p.alerts?'':'Nasihatlar ilovada jadval bo‘yicha keladi.')+
      section('Nasihat manbalari',books.map((b,i)=>check('rd-book-'+i,b.title,p.books.includes(b.id))).join('')+link('catalog','Manbalarni ochish'),!books.length?'Manbani tanlash uchun avval kitob yuklab oling.':!p.books.length?'Nasihat olish uchun kamida bitta manbani tanlang.':p.books.length>1?'Nasihatlar tanlangan kitoblardan navbat bilan keladi.':''),back,{
        catalog:()=>nCatalog(()=>nSettings(back,p),true),permit:()=>App.requestNotifications?.(),
        save:async()=>{await changePrefs(p);if(root.isConnected){if(p.alerts)App.requestNotifications?.();back();}}
      },{kind:'sheet',tools:[['save','Saqlash',null,'Saqlash']]});
    root.onchange=e=>{
      const input=e.target;
      if(input.id==='rd-start' && input.value)p.start=parseTime(input.value);
      if(input.id==='rd-end' && input.value)p.end=parseTime(input.value);
      if(input.id==='rd-hours')p.hours=Number(input.value);
      if(input.id==='rd-alerts')p.alerts=input.checked;
      if(input.id==='rd-sound')p.sound=input.checked;
      if(input.id.startsWith('rd-book-')){
        const id=books[Number(input.id.slice(8))].id;p.books=input.checked?[...p.books,id]:p.books.filter(k=>k!==id);
      }
      nSettings(back,p);
    };
  }
  App.register('qori',{show:qMain,hide:leave,open:qOpen,sync:vSync,disabled:vSync,refresh:()=>{if(currentView==='vird')vDashboard();}});
  App.register('nasihat',{show:nMain,hide:leave,open:id=>id?.startsWith('advice-')?nDetail(id.slice(7),nMain):nMain(),sync:nSync,disabled:nSync,refresh:()=>{if(currentView==='nHome')nMain();}});
})();

