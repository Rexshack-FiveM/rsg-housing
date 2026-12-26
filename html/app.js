// The housing page. It only shows what the server sends and asks for changes.
const app = document.getElementById('app')
const S = { labels: {}, lang: 'en', data: null, view: 'homes', building: null, title: '', filter: 'all', blips: false, inside: false, pos: { x: 0, y: 0 }, people: null, confirm: null, plan: null, decorate: null, asked: {}, busy: false }

function h(tag, props, ...kids) {
  const el = document.createElement(tag)
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null || v === false) continue
    if (k === 'class') el.className = v
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v)
    else if (k.includes('-')) el.setAttribute(k, v)
    else el[k] = v
  }
  for (const kid of kids.flat(Infinity)) if (kid !== null && kid !== undefined && kid !== false) el.append(kid)
  return el
}

const NS = 'http://www.w3.org/2000/svg'
const PATHS = { home: 'M3 11l9-7 9 7M5.5 9.5V20h13V9.5M10 20v-6h4v6', close: 'M6 6l12 12M18 6L6 18' }
function icon(name) {
  const svg = document.createElementNS(NS, 'svg')
  svg.setAttribute('viewBox', '0 0 24 24')
  svg.setAttribute('aria-hidden', 'true')
  const path = document.createElementNS(NS, 'path')
  path.setAttribute('d', PATHS[name])
  svg.append(path)
  return svg
}

const list = (x) => (Array.isArray(x) ? x : []) // an empty Lua table can arrive as an object
const t = (key, ...args) => args.reduce((text, a) => text.replace('%s', () => a), S.labels[key] ?? key).replaceAll('%%', '%')
const money = (n) => '$' + Number(n || 0).toLocaleString('en-US')
const locale = () => { try { return Intl.getCanonicalLocales(S.lang)[0] } catch { return 'en' } }
const day = (s) => new Date(s * 1000).toLocaleString(locale(), { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })
const gap = (home) => Math.hypot(home.x - S.pos.x, home.y - S.pos.y)
const far = (home) => { const d = gap(home); return d >= 1000 ? (d / 1000).toFixed(1) + ' km' : Math.round(d / 10) * 10 + ' m' }

async function post(name, data = {}) {
  try {
    const res = await fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(data) })
    return (await res.json()) || { ok: false, err: 'err_generic' }
  } catch {
    return { ok: false, err: 'err_generic' }
  }
}

function toast(text, good) {
  app.querySelector('.toast')?.remove()
  const el = h('div', { class: good ? 'toast good' : 'toast', role: 'alert' }, text)
  app.append(el)
  setTimeout(() => el.remove(), 4500)
}

// One request at a time; afterwards the page is read again.
async function act(name, data) {
  if (S.busy) return
  S.busy = true
  S.confirm = null
  S.plan = null
  draw()
  const res = await post(name, data)
  if (name !== 'enter' && name !== 'look' && !res.close) {
    const again = await post(S.view === 'garage' ? 'garage' : 'page')
    if (again.ok) S.data = again
  }
  S.busy = false
  S.people = null
  draw()
  if (!res.ok || res.msg) toast(t(res.ok ? res.msg : res.err || 'err_generic', ...list(res.args)), res.ok)
}

const button = (cls, text, onclick, disabled) => h('button', { class: ('btn ' + cls).trim(), onclick, disabled: disabled || S.busy }, text)
// The first press asks, the second does it.
function sure(id, cls, text, question, go, disabled) {
  if (S.confirm === id) return button('stop', question, go)
  return button(cls, text, () => { S.confirm = id; draw() }, disabled)
}

const facts = (o) => [t('class_' + o.class), t('ui_garage', o.garage), t('ui_storage', o.weight)].join(' · ')
const CHIPS = { owned: ['good', 'ui_owned'], rented: ['good', 'ui_rented'], key: ['good', 'ui_key'], free: ['', 'ui_free'], listed: ['', 'ui_listed'], taken: ['bad', 'ui_taken'] }
const chip = (o) => { const [cls, key] = CHIPS[o.access || o.status]; return h('span', { class: ('chip ' + cls).trim() }, t(key)) }
const prices = (o) => o.price ? h('div', { class: 'price' }, money(o.price), o.rent ? h('small', {}, t('ui_a_week', money(o.rent))) : null) : null

// The terms of a mortgage, opened with the button on a home at the door.
function planBox(o, d) {
  if (!d.mortgage.ok) return h('p', { class: 'help plan' }, t('err_credit', d.mortgage.score, d.mortgage.min))
  return h('div', { class: 'people' }, h('small', {}, t('ui_mortgage_help', money(o.mortgage.deposit), d.mortgage.missed)),
    list(o.mortgage.terms).map((m, i) => h('div', { class: 'person' }, h('span', {}, t('ui_term', m.weeks, money(m.weekly))),
      sure(`plan${o.id}-${i}`, 'go', t('ui_choose'), t('ui_buy_sure', money(o.mortgage.deposit)), () => act('mortgage', { id: o.id, price: o.price, term: i + 1 })))))
}

function homeCard(o, atDoor) {
  const d = S.data
  const acts = []
  if (atDoor && !S.inside) {
    if (o.access) acts.push(button('go', t('ui_enter'), () => act('enter', { id: o.id })))
    if (o.status === 'free') acts.push(button('', t('ui_look'), () => act('look', { id: o.id })))
    if (o.price && o.access !== 'owned') {
      if (d.agents > 0 && !list(d.open).includes(o.id)) acts.push(button('go', t('ui_agent'), () => act('agent', { id: o.id })))
      else {
        acts.push(sure('buy' + o.id, 'go', t('ui_buy'), t('ui_buy_sure', money(o.price)), () => act('buy', { id: o.id, price: o.price })))
        if (o.mortgage && d.mortgage) acts.push(h('button', { class: 'btn', disabled: S.busy, 'aria-expanded': String(S.plan === o.id), onclick: () => { S.plan = S.plan === o.id ? null : o.id; S.confirm = null; draw() } }, t('ui_mortgage')))
        if (o.rent) acts.push(sure('rent' + o.id, 'go', t('ui_rent'), t('ui_rent_sure', money(o.rent)), () => act('rent', { id: o.id, price: o.rent })))
      }
    }
    if (o.status !== 'free' && !o.access) acts.push(button('', t('ui_ring'), () => act('ring', { id: o.id })))
  } else if (!atDoor) acts.push(button('', t('ui_waypoint'), () => post('waypoint', { id: o.id })))
  return h('div', { class: 'card' },
    h('div', { class: 'top' }, h('div', { class: 'name' }, o.name, h('small', {}, facts(o), atDoor ? null : ' · ' + far(o))), chip(o), prices(o)),
    acts.length ? h('div', { class: 'acts' }, acts) : null,
    atDoor && S.plan === o.id && o.mortgage && d.mortgage ? planBox(o, d) : null)
}

function doorPage(d) {
  const here = list(d.homes).filter((o) => o.building === S.building)
  return [h('p', { class: 'help' }, t(d.agents > 0 ? 'ui_door_agent' : 'ui_door_help')), here.map((o) => homeCard(o, true))]
}

const FILTERS = ['all', 'small', 'medium', 'luxury', 'house', 'penthouse', 'mansion']
function homesPage(d) {
  const rows = list(d.homes).filter((o) => o.price && (S.filter === 'all' || o.class === S.filter)).sort((a, b) => a.price - b.price || gap(a) - gap(b))
  return [h('p', { class: 'help' }, t('ui_homes_help', d.maxHomes)),
    h('div', { class: 'filters' }, FILTERS.map((f) => h('button', { class: 'btn', 'aria-pressed': String(S.filter === f), onclick: () => { S.filter = f; draw() } }, t(f === 'all' ? 'ui_all' : 'class_' + f))),
      h('button', { class: 'btn', 'aria-pressed': String(S.blips), onclick: () => { S.blips = !S.blips; post('blips', { on: S.blips }); draw() } }, t('ui_blips'))),
    rows.length ? rows.map((o) => homeCard(o, false)) : h('p', { class: 'help' }, t('ui_none'))]
}

// What a mansion looks like. Every choice is saved and shown at once.
function lookBox(m, d) {
  return h('div', { class: 'people' }, h('small', {}, t('ui_decorate_help')), list(d.looks).map((g) => h('div', { class: 'look' }, h('b', {}, t('look_' + g.name)),
    h('div', { class: 'filters' }, list(g.options).map((o) => h('button', { class: 'btn', disabled: S.busy, 'aria-pressed': String(m.look[g.name] === o), onclick: () => act('decorate', { id: m.id, group: g.name, value: o }) }, t(`look_${g.name}_${o}`)))))))
}

async function findPeople(id) {
  const res = await post('nearby')
  S.people = { id, rows: res.ok ? list(res.people) : [] }
  draw()
}

function mineCard(m, d) {
  const rented = m.kind === 'rented'
  const owes = m.debt > 0
  const input = h('input', { type: 'text', inputMode: 'numeric', maxLength: 9, placeholder: t('ui_your_price'), 'aria-label': t('ui_your_price'), value: S.asked[m.id] ?? '',
    oninput: () => { S.asked[m.id] = input.value }, onfocus: () => post('typing', { on: true }), onblur: () => post('typing', { on: false }) })
  const keys = list(m.keys)
  return h('div', { class: 'card' },
    h('div', { class: 'top' },
      h('div', { class: 'name' }, m.name, h('small', {}, `${t('class_' + m.class)} · ${t('ui_cars', m.cars, m.garage)}`),
        rented || owes ? h('small', {}, t('ui_due', money(owes ? Math.min(m.rent, m.debt) : m.rent), day(m.due))) : null,
        owes ? h('small', {}, t('ui_owed', money(m.debt))) : null),
      (rented || owes) && m.missed > 0 ? h('span', { class: 'chip bad' }, t('ui_missed', m.missed, owes ? d.mortgage?.missed ?? d.maxMissed : d.maxMissed)) : null,
      h('span', { class: 'chip good' }, t(rented ? 'ui_rented' : 'ui_owned'))),
    h('div', { class: 'acts' }, button('', t('ui_waypoint'), () => post('waypoint', { id: m.id })),
      rented ? [button('', t('ui_pay'), () => act('payRent', { id: m.id })), sure('end' + m.id, '', t('ui_end'), t('ui_end_sure'), () => act('endRent', { id: m.id }))]
        : m.listed > 0 ? [h('span', { class: 'chip' }, t('ui_offered', money(m.listed))), button('', t('ui_unlist'), () => act('list', { id: m.id, price: 0 }))]
          : [input, button('', t('ui_list'), () => act('list', { id: m.id, price: Number(String(S.asked[m.id] || '').replace(/\D/g, '')) }))],
      owes ? [button('', t('ui_pay'), () => act('payRent', { id: m.id })), sure('off' + m.id, '', t('ui_payoff', money(m.settle)), t('ui_buy_sure', money(m.settle)), () => act('settle', { id: m.id, price: m.settle }))] : null,
      m.look ? h('button', { class: 'btn', disabled: S.busy, 'aria-expanded': String(S.decorate === m.id), onclick: () => { S.decorate = S.decorate === m.id ? null : m.id; draw() } }, t('ui_decorate')) : null,
      rented || !m.sell ? null : sure('sell' + m.id, '', t('ui_sell', money(m.sell)), t('ui_sell_sure', money(m.sell)), () => act('sell', { id: m.id, price: m.sell }))),
    m.look && S.decorate === m.id ? lookBox(m, d) : null,
    h('div', { class: 'people' }, h('small', {}, t('ui_keys', keys.length, d.maxKeys)),
      keys.map((k) => h('div', { class: 'person' }, h('span', {}, k.name), button('', t('ui_take_key'), () => act('takeKey', { id: m.id, cid: k.cid })))),
      S.people?.id === m.id ? (S.people.rows.length ? S.people.rows.map((p) => h('div', { class: 'person' }, h('span', {}, p.name), button('go', t('ui_give'), () => act('giveKey', { id: m.id, target: p.id })))) : h('small', {}, t('ui_nobody')))
        : keys.length < d.maxKeys ? h('div', { class: 'acts' }, button('', t('ui_give_key'), () => findPeople(m.id))) : null))
}

function minePage(d) {
  const mine = list(d.mine)
  const shared = list(d.homes).filter((o) => o.access === 'key')
  const kept = list(d.storage)
  return [h('p', { class: 'help' }, t('ui_mine_help', d.sellBack, d.range.min, d.range.max)),
    mine.length ? mine.map((m) => mineCard(m, d)) : h('p', { class: 'help' }, t('ui_no_home')),
    shared.length ? [h('h2', {}, t('ui_shared')), shared.map((o) => homeCard(o, false))] : null,
    kept.length ? [h('h2', {}, t('ui_kept')), h('p', { class: 'help' }, t('ui_kept_help')), kept.map((s) => h('div', { class: 'card' },
      h('div', { class: 'top' }, h('div', { class: 'name' }, s.name), button('go', t('ui_collect'), () => act('belongings', { stash: s.stash }), !d.office))))] : null]
}

function garagePage(d) {
  const cars = list(d.cars)
  return [h('p', { class: 'help' }, t('ui_garage_help')),
    list(d.homes).map((o) => h('p', { class: 'help' }, `${o.name}: ${t('ui_spaces', o.free, o.garage)}`)),
    cars.length ? cars.map((c) => h('div', { class: 'card' }, h('div', { class: 'top' }, h('div', { class: 'name' }, c.label, h('small', {}, `${c.plate} · ${t('ui_car_state', c.fuel, c.health)}`)),
      button('go', t('ui_take_car'), () => act('takeCar', { plate: c.plate }))))) : h('p', { class: 'help' }, t('ui_no_cars'))]
}

const PAGES = { door: doorPage, homes: homesPage, mine: minePage, garage: garagePage }

function draw() {
  if (!S.data) return
  const close = t('ui_close')
  const tabs = S.view === 'garage' ? ['garage'] : [S.building ? 'door' : null, 'homes', 'mine'].filter(Boolean)
  const names = { door: S.title, homes: t('ui_tab_homes'), mine: t('ui_tab_mine'), garage: S.title }
  const scroll = app.querySelector('.view')?.scrollTop || 0
  app.replaceChildren(
    h('div', { class: 'head' }, h('div', { class: 'logo' }, icon('home')), h('h1', {}, t(S.view === 'garage' ? 'ui_title_garage' : 'ui_title')),
      h('button', { class: 'x', title: close, 'aria-label': close, onclick: () => post('close') }, icon('close'))),
    h('div', { class: 'tabs' }, tabs.map((v) => h('button', { class: v === S.view ? 'tab on' : 'tab', 'aria-pressed': String(v === S.view), onclick: () => { S.view = v; S.confirm = null; S.plan = null; draw(); app.querySelector('.view').scrollTop = 0 } }, names[v]))),
    h('div', { class: 'view' }, PAGES[S.view](S.data)))
  app.querySelector('.view').scrollTop = scroll
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'close') app.hidden = true
  if (data.action === 'open') {
    Object.assign(S, { labels: data.labels, lang: data.lang, data: data.data, view: data.view, building: data.building ?? null, title: data.title || '', blips: data.blips, inside: data.inside, pos: data.pos, people: null, confirm: null, plan: null, decorate: null, busy: false })
    draw()
    app.querySelector('.view').scrollTop = 0
    app.hidden = false
  }
})
window.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !app.hidden) post('close') })
