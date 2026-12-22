'use strict';
const App = (() => {
  const modules = new Map();
  const widgetRowsByModule = new Map();
  const names = {namoz:'Namoz', qori:'Qori', nasihat:'Nasihat', hisob:'Hisob', eslatmalar:'Eslatmalar'};
  const glyph = appSymbols;
  const by = id => document.getElementById(id);
  const device = window.Device;
  let menu, draft, active, backAction, panel=false, timer, running=false;
  const esc = value => String(value ?? '').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  function get(key, fallback) {
    const raw = device ? device.read(key) : localStorage.getItem(key);
    return raw == null ? fallback : JSON.parse(raw);
  }
  function set(key, value) {
    const raw = JSON.stringify(value);
    if (device) {
      if (!device.write(key,raw)) { toast('Saqlash uchun telefonda joy yetarli emas.'); throw Error('Saqlanmadi'); }
    } else localStorage.setItem(key,raw);
    return value;
  }
  function loadMenu() {
    const base = Object.keys(names), saved = get('menu', {});
    const order = [...new Set([...(saved.order || []), ...base])].filter(id => names[id]);
    let on = order.filter(id => !saved.on || saved.on.includes(id));
    if (!on.length) on = [order[0]];
    return {order,on,primary:on.includes(saved.primary) ? saved.primary : on[0]};
  }
  let screenStyle = {};
  function page(title, html, back) {
    backAction = typeof back === 'function' ? back : null;
    by('dock').replaceChildren();
    by('dock').hidden = true;
    by('main').innerHTML = html;
    by('main').scrollTop = 0;
    screenStyle = {
      title, kind: panel ? 'sheet' : (backAction ? 'push' : 'root'),
      actions: [], leading: null
    };
    chrome();
  }
  function barButton(element, item) {
    element.type = 'button';
    element.className = 'bar-button' + (item.text ? ' bar-text' : '');
    element.dataset.icon = item.icon || '';
    element.setAttribute('aria-label', item.label || item.text || '');
    element.disabled = !!item.disabled;
    if (item.text) element.textContent = item.text;
    else element.innerHTML = glyph(item.icon, item.size || 22);
    element.onclick = item.run;
  }
  function chrome(options = {}) {
    Object.assign(screenStyle, options);
    const {kind, title, leading, actions} = screenStyle;
    const sheet = kind === 'sheet', root = kind === 'root';
    document.body.dataset.screen = kind;
    document.body.dataset.module = active || '';
    by('title').textContent = title || '';
    by('title').classList.toggle('long-title',sheet && title?.length > 15);
    by('toolbar').hidden = kind === 'immersive';
    const gear = root && !panel && active === menu.primary && !leading;
    const showBack = !!(leading || (!root && backAction));
    by('back').hidden = !showBack;
    by('settings').hidden = !gear;
    by('leading').hidden = !(showBack || gear);
    if (showBack) barButton(by('back'), leading || {
      label: sheet ? 'Yopish' : 'Orqaga', icon: sheet ? 'close' : 'back', run: () => backAction?.()
    });
    const right = by('trailing');
    right.replaceChildren();
    right.hidden = !actions?.length;
    for (const action of actions || []) {
      const button = document.createElement('button');
      barButton(button, action);
      right.append(button);
    }
    tabs();
    updateSystemBars();
  }
  function updateSystemBars() {
    if (device?.presentation) device.presentation(screenStyle.kind === 'immersive' && !screenStyle.fullscreen ? 'reader' : (screenStyle.kind || 'root'),document.documentElement.dataset.theme === 'dark');
  }
  function insets(top, bottom) {
    // Match the approved portrait header baseline and floating tab margin across system bar sizes.
    const style=document.documentElement.style;
    style.setProperty('--phone-top-room',Math.max(0,59-top)+'px');
    style.setProperty('--phone-bottom-room',Math.max(2,19-bottom)+'px');
  }
  function dock(selector) {
    const node = typeof selector === 'string' ? by('main').querySelector(selector) : selector;
    if (!node) return;
    by('dock').replaceChildren(node);
    by('dock').hidden = false;
  }
  function tabs() {
    const hide = menu.on.length < 2 || panel || screenStyle.kind === 'immersive' ||
      !(screenStyle.tabs ?? (screenStyle.kind === 'root'));
    by('tabs').hidden = hide;
    const ids = menu.order.filter(enabled);
    by('tabs').style.setProperty('--tab-count', ids.length);
    by('tabs').innerHTML = ids.map(id =>
      '<button data-module="'+id+'" '+(active===id?'aria-current="page"':'')+'><span class="tab-symbol">'+glyph(id,30,true)+'</span><span>'+names[id]+'</span></button>').join('');
  }
  function enabled(id) { return menu ? menu.on.includes(id) : loadMenu().on.includes(id); }
  function route(id, item) {
    if (!enabled(id) || !modules.has(id)) return;
    const previous = modules.get(active);
    if (previous && previous.hide) previous.hide();
    panel = false;
    active = id;
    const module = modules.get(id);
    if (item && module.open) module.open(item);
    else module.show();
  }
  function applyTheme() {
    const theme = get('appearance','system');
    const dark = theme === 'dark' || (theme === 'system' && systemDark());
    document.documentElement.dataset.theme = dark ? 'dark' : 'light';
    if (device?.presentation) updateSystemBars();
    else if (device) device.theme(dark);
  }
  function settings() {
    if (!panel) {
      modules.get(active)?.hide?.();
      draft = JSON.parse(JSON.stringify(menu));
    }
    panel = true;
    const theme = get('appearance','system');
    const choices = Object.entries({system:'Tizim', light:'Yorug‘', dark:'Qorong‘i'}).map(([id,label]) =>
      '<button data-theme-choice="'+id+'" aria-pressed="'+(theme===id)+'">'+label+'</button>').join('');
    const rows = draft.order.map(id => {
      const on = draft.on.includes(id), primary = id === draft.primary;
      return '<div class="menu-line" data-id="'+id+'"><span class="menu-name">'+glyph(id,24)+names[id]+'</span>'+
        '<button class="menu-star" data-star="'+id+'" aria-label="'+names[id]+' — asosiy menyu" aria-pressed="'+primary+'" '+(!on?'disabled':'')+'>'+glyph('star',21,primary)+'</button>'+
        '<input type="checkbox" class="ios-switch" role="switch" aria-label="'+names[id]+' bo‘limini yoqish" data-enable="'+id+'" '+(on?'checked':'')+' '+(on&&draft.on.length===1?'disabled':'')+'>'+
        '<button class="grip" data-reorder="'+id+'" aria-label="'+names[id]+' tartibini o‘zgartirish" aria-haspopup="dialog">'+glyph('reorder',20)+'</button></div>';
    }).join('');
    page('Sozlamalar','<div class="app-settings"><section class="appearance-card"><h2>Ko‘rinish</h2><div class="ios-segments">'+choices+
      '</div></section><section><h2>Mening menyularim</h2><div class="menu-head"><span>Menyu</span><span>Asosiy</span><span>Yoqish</span><span></span></div>'+
      '<div class="menu-list">'+rows+'</div><p class="settings-note">★ bilan ilova ochiladigan menyuni tanlang. Tartibni o‘zgartirish uchun ≡ belgisini suring.</p>'+
      (draft.on.length<draft.order.length?'<p class="settings-note">O‘chirilgan bo‘limning eslatmalari va vidjetlari to‘xtaydi. Ma’lumotlari saqlanadi.</p>':'')+
      '</section><button class="widget-link" id="widgets">'+glyph('grid',19)+'Vidjetlar<span>'+glyph('chevron',13)+'</span></button></div>',()=>route(active));
    chrome({kind:'sheet',actions:[{text:'Saqlash',run:saveMenu}]});
    by('main').querySelectorAll('[data-theme-choice]').forEach(b=>b.onclick=()=>{
      set('appearance',b.dataset.themeChoice); applyTheme(); settings();
    });
    by('main').querySelectorAll('[data-star]').forEach(b=>b.onclick=()=>{draft.primary=b.dataset.star;settings();});
    by('main').querySelectorAll('[data-enable]').forEach(b=>b.onchange=()=>{
      const id=b.dataset.enable;
      draft.on=b.checked?[...draft.on,id]:draft.on.filter(n=>n!==id);
      if (!draft.on.includes(draft.primary)) draft.primary=draft.order.find(n=>draft.on.includes(n));
      settings();
    });
    by('main').querySelectorAll('[data-reorder]').forEach(bindReorder);
    by('widgets').onclick=()=>WidgetGallery.show(settings);
  }
  function bindReorder(grip) {
    const row = grip.parentElement, list = row.parentElement;
    let start, moved;
    grip.onpointerdown = e => {
      start=e.clientY; moved=false;
      list.onpointermove=move;
      list.onpointerup=finish;
      list.onpointercancel=finish;
      row.classList.add('lifting');
    };
    function move(e) {
      if (start == null || Math.abs(e.clientY-start)<4 && !moved) return;
      if (!moved) list.setPointerCapture(e.pointerId);
      moved=true;
      for (const peer of list.children) {
        if (peer===row) continue;
        const rect=peer.getBoundingClientRect();
        if (e.clientY>=rect.top && e.clientY<rect.bottom) {
          list.insertBefore(row,e.clientY<rect.top+rect.height/2?peer:peer.nextSibling);
          break;
        }
      }
    };
    function finish() {
      if (start==null) return;
      start=null;row.classList.remove('lifting');
      list.onpointermove=list.onpointerup=list.onpointercancel=null;
      draft.order=Array.from(list.children,r=>r.dataset.id);
    }
    grip.onpointerup=finish; grip.onpointercancel=finish;
    grip.onclick=()=>{
      if (moved) {moved=false;return;}
      const id=row.dataset.id, rank=draft.order.indexOf(id);
      const dialog=document.createElement('dialog');
      dialog.className='order-dialog';
      dialog.innerHTML='<h3>'+names[id]+'</h3><button data-delta="-1" '+(rank===0?'disabled':'')+'>Yuqoriga</button><button data-delta="1" '+(rank===draft.order.length-1?'disabled':'')+'>Pastga</button><button data-close>Yopish</button>';
      by('main').append(dialog);
      dialog.addEventListener('close',()=>dialog.remove());
      dialog.onclick=e=>{
        const choice=e.target.closest('button');
        if (!choice) return;
        dialog.close();
        if (choice.hasAttribute('data-delta')) {
          const index=rank+Number(choice.dataset.delta);
          [draft.order[rank],draft.order[index]]=[draft.order[index],draft.order[rank]];
          settings();
        }
      };
      dialog.showModal();
    };
  }
  function saveMenu() {
    const old=menu;
    set('menu',draft);menu=loadMenu();
    for (const id of old.on) if (!enabled(id)) {
      notifyPlan(id,[]); widgetTimeline(id,[]); widget(id,names[id],'Bo‘lim o‘chirilgan');
      modules.get(id)?.disabled?.();
    }
    route(enabled(active)?active:menu.primary);
    sync();
  }
  function toast(text) {
    if (device) {device.showToast(String(text));return;}
    clearTimeout(timer);by('message').textContent=text;by('message').hidden=false;
    timer=setTimeout(()=>by('message').hidden=true,3200);
  }
  async function read(url) {
    const response=await fetch(url,{cache:'no-store'});
    if (!response.ok) throw Error('Yuklab bo‘lmadi ('+response.status+')');
    return response.text();
  }
  function sync() {
    for (const id of menu.on) {
      const module=modules.get(id);
      if (module?.sync) Promise.resolve().then(()=>module.sync()).catch(e=>console.warn(id,e));
    }
  }
  function notifyPlan(id,events) { if (device) device.plan(id,JSON.stringify(enabled(id)?events:[])); }
  function widget(id,title,body) {
    if (!enabled(id)) {title=names[id];body='Bo‘lim o‘chirilgan';}
    const last=get('widget.'+id,{});
    if (last.title!==title || last.body!==body) set('widget.'+id,{title,body});
    if (device) device.widget(id,title,body);
  }
  function widgetTimeline(id,entries) {
    const rows=enabled(id)?entries:[];
    widgetRowsByModule.set(id,rows);
    if (device) device.timeline(id,JSON.stringify(rows));
  }
  function widgetRows(id) {
    return widgetRowsByModule.get(id) || (device ? JSON.parse(device.getWidgetTimeline(id)) : []);
  }
  function widgetAppearance(mode) {
    if (!['system','light','dark'].includes(mode)) return;
    set('widget.appearance',mode);
    if (device) device.widgetAppearance(mode);
  }
  function systemDark() {return device ? device.dark() : matchMedia('(prefers-color-scheme: dark)').matches;}
  function start() {
    menu=loadMenu();applyTheme();by('settings').innerHTML=glyph('gear',22);
    by('settings').onclick=settings;by('back').onclick=()=>backAction?.();
    by('tabs').onclick=e=>{const b=e.target.closest('[data-module]');if(b)route(b.dataset.module);};
    route(menu.primary);running=true;sync();
  }
  return {esc,get,set,enabled,page,chrome,dock,glyph,insets,route,applyTheme,toast,notifyPlan,widget,widgetTimeline,widgetRows,widgetAppearance,systemDark,start,
    get active(){return panel?null:active;}, register:(id,module)=>modules.set(id,module),
    back(){
      const open = Array.from(document.querySelectorAll('dialog[open]')).pop();
      if (open) {
        if (open.dispatchEvent(new Event('cancel',{cancelable:true})) && open.open) open.close();
        return true;
      }
      if (!backAction) return false;
      backAction();return true;
    },
    headphoneOutput:()=>device ? device.headphoneOutput() : false,
    audioSource:url=>'service/audio?url='+encodeURIComponent(url),
    asset:read,remote:url=>read('service/read?url='+encodeURIComponent(url)),
    cachePdf:url=>read('service/book?url='+encodeURIComponent(url)),pdf:(path,page,title)=>device?.pdf(path,page||1,title || "Kitob",document.documentElement.dataset.theme === "dark"),
    share:text=>device ? device.share(text) : navigator.share?.({text}),
    permissions:()=>device ? JSON.parse(device.permissions()) : {notifications:false,exact:false},
    requestExact:()=>device?.requestExact(),requestNotifications:()=>device?.requestNotifications(),
    notificationSettings:()=>device?.notificationSettings(),
    pause(){running=false;},
    resume(){if(running)return;running=true;applyTheme();if(!panel) modules.get(active)?.refresh?.();sync();}
  };
})();
