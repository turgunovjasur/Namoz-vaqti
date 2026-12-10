(() => {
  'use strict';
  const modules={namoz:'Namoz',hisob:'Hisob',eslatmalar:'Eslatmalar',nasihat:'Nasihat'};
  const sizes={small:'Kichik',medium:'O‘rta',large:'Katta'};
  const colors={system:'Tizim',light:'Yorug‘',dark:'Qorong‘i'};
  const icons={namoz:'moon',hisob:'hisob',eslatmalar:'bell',nasihat:'book'};
  function widgetIcon(name,size) {
    const path={moon:'M20 15.3A9 9 0 0 1 8.7 4 9 9 0 1 0 20 15.3Z',pin:'M12 21s6-6.8 6-12a6 6 0 1 0-12 0c0 5.2 6 12 6 12Zm2-12a2 2 0 1 1-4 0 2 2 0 1 1 4 0Z'}[name];
    return path?`<svg width="${size}" height="${size}" aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"><path d="${path}"/></svg>`:App.glyph(name,size);
  }
  const esc=value=>App.esc(String(value));
  const months=['yanvar','fevral','mart','aprel','may','iyun','iyul','avgust','sentabr','oktabr','noyabr','dekabr'];
  const pad=n=>String(n).padStart(2,'0');
  // Tashkent time matches the shared prayer clock used for the schedule and widget dates.
  const local=at=>new Date(at+5*3600000);
  const day=at=>local(at).toISOString().slice(0,10);
  const time=at=>pad(local(at).getUTCHours())+':'+pad(local(at).getUTCMinutes());
  function dateLabel(at,now) {
    const d=local(at);
    return (day(at)===day(now)?'Bugun':day(at)===day(now-86400000)?'Kecha':d.getUTCDate()+'-'+months[d.getUTCMonth()])+', '+time(at);
  }
  function remaining(target,now) {
    const mins=Math.max(0,Math.ceil((target-now)/60000)), h=Math.floor(mins/60),m=mins%60;
    return (h?`${h} soat`:'')+(h && m?' ':'')+(m || !h ? `${m} daqiqa`:'');
  }
  function sample(module) {
    const midnight=Date.parse(day(Date.now())+'T00:00:00+05:00'),now=midnight+(8*60+4)*60000;
    if(module==='namoz') {
      const schedule=[['Bomdod','05:45'],['Quyosh','07:06'],['Peshin','12:07'],['Asr','15:26'],['Shom','17:12'],['Xufton','18:29']].map(([name,time])=>{
        const [h,m]=time.split(':').map(Number);return {name,time,at:midnight+(h*60+m)*60000};
      });
      return {now,row:{...schedule[2],day:day(now),region:'Toshkent shahri',schedule}};
    }
    if(module==='eslatmalar') return {now,row:{items:[['Kitob o‘qish','10 sahifa mutolaa qiling.',30],['Tushlik tanaffusi','Biroz dam oling.',120],['Onamga qo‘ng‘iroq','Hol-ahvol so‘rash.',240],['Kun rejasi','Bugungi ishlarni ko‘rib chiqing.',360]].map(([title,note,ago])=>({title,note,at:now-ago*60000}))}};
    return {now,row:{unreadCount:2,items:[{title:'Yaxshi so‘z',text:'Bugun bir kishiga samimiy yaxshi so‘z ayting. Kichik e’tibor ham insonning ko‘nglini ko‘taradi.',at:now-60000},{title:'Vaqtni qadrlash',text:'Muhim ish uchun bugun ozgina vaqt ajrating.',at:now-3600000}]}};
  }
  const empty=label=>`<div class="wg-empty">${esc(label)}</div>`;
  const emptyIcon=(name,label)=>`<div class="wg-empty-icon" role="img" aria-label="${esc(label)}">${widgetIcon(name,44)}</div>`;
  function prayer(row,size,now) {
    if(!row.name || !row.time) return empty('Jadvalni yuklash uchun Namoz bo‘limini oching.');
    const small=size==='small',target=row.at || row.until;
    let html=(small?`<div class="wg-location">${widgetIcon('pin',12)} ${esc(row.region || '')}</div>`:'')+
      `<div class="wg-prayer"><b>${esc(row.name)}</b><strong>${esc(row.time)}</strong>`+
      (!small?`<span>Qoldi: ${esc(remaining(target,now))}</span>`:'')+(row.day!==day(now)?'<small>Ertaga</small>':'')+'</div>';
    if(size==='large') html+='<div class="wg-times">'+(row.schedule || []).map(p=>`<div class="${p.at===target?'wg-next':''}"><span>${esc(p.name)}</span><b>${esc(p.time)}</b></div>`).join('')+'</div>';
    return html;
  }
  function reminders(row,size,now) {
    const items=row.items || [];
    if(!items.length) return emptyIcon('bell','Vaqti o‘tgan eslatma yo‘q');
    if(size!=='large') {
      const item=items[0];
      return `<div class="wg-single"><small>${esc(dateLabel(item.at,now))}</small><strong>${esc(item.title)}</strong>${size==='medium' && item.note ? `<span>${esc(item.note)}</span>`:''}</div>`;
    }
    return '<small>Oxirgi eslatmalar</small><div class="wg-list">'+items.slice(0,4).map(item=>`<div class="wg-reminder"><div class="wg-stamp"><b>${time(item.at)}</b>${day(item.at)===day(now)?'':`<small>${esc(dateLabel(item.at,now).split(',')[0])}</small>`}</div><div><b>${esc(item.title)}</b><span>${esc(item.note || '')}</span></div></div>`).join('')+'</div>';
  }
  function advice(row,size,now) {
    if(size==='small') return row.unreadCount ? `<div class="wg-unread" aria-label="${esc(row.unreadCount)} ta o‘qilmagan nasihat">${esc(row.unreadCount)} ta</div>` : emptyIcon('book','Yangi nasihat yo‘q');
    const items=row.items || []; if(!items.length) return emptyIcon('book','Nasihat yo‘q');
    return (size==='large'?'<small>So‘nggi nasihatlar</small>':'')+'<div class="wg-list">'+items.slice(0,size==='large'?3:1).map(item=>`<div class="wg-advice"><small>${esc(dateLabel(item.at,now))}</small><b>${esc(item.title)}</b><span>${esc(item.text || '')}</span></div>`).join('')+'</div>';
  }
  let moduleID,size,examples,back,tick;
  function preview() {
    const box=document.getElementById('wg-preview');if(!box)return;
    const mode=App.get('widget.appearance','system'), dark=mode==='dark' || (mode==='system' && App.systemDark());
    const now=Date.now(), data=examples ? sample(moduleID) : {now,row:(App.widgetRows(moduleID) || []).find(r=>r.until>now) || {}};
    const r=data.row;
    box.className=`wg-widget wg-${size}${dark?' wg-dark':''}`;
    box.setAttribute('aria-label',modules[moduleID]+' · '+sizes[size]);
    const location=moduleID==='namoz' && size!=='small' && r.region ? `<small>${widgetIcon('pin',12)} ${esc(r.region)}</small>`:'';
    let html=`<div class="wg-heading"><b><span aria-hidden="true">${widgetIcon(icons[moduleID],17)}</span> ${modules[moduleID]}</b>${location}</div>`;
    if(moduleID==='namoz') html+=prayer(r,size,data.now);
    else if(moduleID==='eslatmalar') html+=reminders(r,size,data.now);
    else if(moduleID==='nasihat') html+=advice(r,size,data.now);
    else html+='<div class="wg-add"><span aria-hidden="true">＋</span><b>Yozuv qo‘shish</b></div>';
    box.innerHTML=html;
  }
  function chips(options,current,attribute) {
    return '<div class="wg-chips">'+Object.entries(options).map(([id,label])=>`<button type="button" data-${attribute}="${id}" aria-pressed="${id===current}">${esc(label)}</button>`).join('')+'</div>';
  }
  function render() {
    clearTimeout(tick);
    const enabled=Object.fromEntries(Object.entries(modules).filter(([id])=>App.enabled(id)));
    if(!Object.keys(enabled).length) {App.page('Vidjetlar','<div class="card">Vidjetlar uchun Namoz, Hisob, Eslatmalar yoki Nasihat bo‘limini yoqing.</div>',back);App.chrome({kind:'push',tabs:false});return;}
    if(!enabled[moduleID])moduleID=Object.keys(enabled)[0];
    if(moduleID==='hisob' && size==='large')size='medium';
    const options=moduleID==='hisob'?{small:sizes.small,medium:sizes.medium}:sizes;
    const appearance=App.get('widget.appearance','system');
    App.page('Vidjetlar',`<div id="wg"><div class="wg-section-label">Vidjetni tanlash</div><section class="card wg-choices">${chips(enabled,moduleID,'wg-module')}${chips(options,size,'wg-size')}<label class="wg-toggle"><span>Namunaviy ma’lumotlar</span><input id="wg-examples" type="checkbox" role="switch" ${examples?'checked':''}></label></section><div id="wg-preview"></div>`+
      (moduleID==='hisob'?'<button id="wg-add" class="card">'+App.glyph('plus',18)+' Hisob qo‘shish</button>':'')+
      `<div class="wg-section-label">Barcha vidjetlar</div><section class="card wg-color"><label class="wg-theme">Rang rejimi<select id="wg-mode">${Object.entries(colors).map(([id,label])=>`<option value="${id}" ${id===appearance?'selected':''}>${label}</option>`).join('')}</select></label></section>${appearance==='system'?'<p class="wg-footnote">Ranglar telefon ko‘rinishiga moslashadi.</p>':''}<details class="card"><summary>Bosh ekranga qo‘shish</summary><ol><li>Bosh ekrandagi bo‘sh joyni bosib turing.</li><li>«Vidjetlar» ro‘yxatidan «Yordamchi»ni oching.</li><li>«${modules[moduleID]}» vidjetini bosh ekranga joylang. O‘lchamini o‘zgartirish uchun vidjetni bosib turing.</li></ol></details></div>`,()=>{clearTimeout(tick);back();});
    App.chrome({kind:'push',tabs:false});
    const root=document.getElementById('wg');
    root.querySelectorAll('[data-wg-module]').forEach(b=>b.onclick=()=>{moduleID=b.dataset.wgModule;render();});
    root.querySelectorAll('[data-wg-size]').forEach(b=>b.onclick=()=>{size=b.dataset.wgSize;render();});
    document.getElementById('wg-examples').onchange=e=>{examples=e.target.checked;render();};
    document.getElementById('wg-mode').onchange=e=>{try{App.widgetAppearance(e.target.value);}catch(_){App.toast('Vidjet ko‘rinishi saqlanmadi.');}render();};
    const add=document.getElementById('wg-add');if(add)add.onclick=()=>{clearTimeout(tick);App.route('hisob','add');};
    preview();
    if(!examples && moduleID!=='hisob') {
      const update=()=>{if(!document.getElementById('wg-preview'))return;preview();tick=setTimeout(update,60000-Date.now()%60000);};
      tick=setTimeout(update,60000-Date.now()%60000);
    }
  }
  window.WidgetGallery={show(onBack){moduleID='namoz';size='medium';examples=false;back=onBack;render();}};
})();
