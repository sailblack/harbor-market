// sail.black GenUI: the desktop half. Draws ::sbui{id="..."} boards stored by the sb_board tool.
// Plain ESM, no build step. Styles live in board.css and are served by dashboard/plugin_api.py.
import { TRANSCRIPT_DIRECTIVE_AREA } from '@hermes/plugin-sdk'
import { useEffect, useState } from 'react'
import { jsx, jsxs } from 'react/jsx-runtime'

const ID = 'sailblack-genui'
const STYLE_ID = 'sailblack-genui-css'
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

const h = (tag, props, ...children) => {
  const { key, ...rest } = props || {}
  const kids = children.flat().filter(c => c !== null && c !== undefined && c !== false)
  return kids.length > 1 ? jsxs(tag, { ...rest, children: kids }, key) : jsx(tag, { ...rest, children: kids[0] }, key)
}

const isNum = v => typeof v === 'string' && /^[-+]?[€$]?\s?[\d.,]+\s?(%|€|EUR)?$/.test(v.trim())

function Title({ text }) {
  return text ? h('div', { className: 'sb-block-title' }, text) : null
}

function Img({ src, className, alt }) {
  const [broken, setBroken] = useState(false)
  if (!src || broken) return h('div', { className: className + ' sb-img-missing', 'aria-hidden': true })
  return h('img', { src, className, alt: alt || '', loading: 'lazy', referrerPolicy: 'no-referrer', onError: () => setBroken(true) })
}

function MaybeLink({ href, className, children }) {
  return href
    ? h('a', { href, className, target: '_blank', rel: 'noopener noreferrer' }, children)
    : h('div', { className }, children)
}

function Profile({ b }) {
  const initials = (b.name || '?').split(/\s+/).map(w => w[0]).slice(0, 2).join('')
  return h('section', { className: 'sb-card sb-profile' },
    h('div', { className: 'sb-profile-head' },
      b.avatar
        ? h(Img, { src: b.avatar, className: 'sb-avatar', alt: b.name })
        : h('div', { className: 'sb-avatar sb-avatar-fallback' }, initials),
      h('div', null,
        h('h3', { className: 'sb-profile-name' }, b.link ? h('a', { href: b.link, className: 'sb-link', target: '_blank', rel: 'noopener noreferrer' }, b.name) : b.name),
        b.headline ? h('p', { className: 'sb-profile-headline' }, b.headline) : null,
        b.location ? h('div', { className: 'sb-chips' }, h('span', { className: 'sb-chip' }, b.location)) : null)),
    b.bio ? h('p', { className: 'sb-profile-bio' }, b.bio) : null,
    b.stats && b.stats.length
      ? h('div', { className: 'sb-stats' }, b.stats.map((s, i) =>
          h('div', { key: i, className: 'sb-stat' },
            h('div', { className: 'sb-stat-label' }, s.label),
            h('div', { className: 'sb-stat-value' }, s.value))))
      : null)
}

function Kpis({ b }) {
  return h('section', null, h(Title, { text: b.title }),
    h('div', { className: 'sb-kpis' }, b.items.map((it, i) =>
      h('div', { key: i, className: 'sb-card sb-kpi' },
        h('div', { className: 'sb-kpi-label' }, it.label),
        h('div', { className: 'sb-kpi-value' }, it.value),
        it.hint ? h('div', { className: 'sb-kpi-hint' }, it.hint) : null))))
}

function List({ b }) {
  return h('section', { className: 'sb-card sb-list' }, h(Title, { text: b.title }),
    b.items.map((it, i) =>
      h(MaybeLink, { key: i, href: it.link, className: 'sb-list-row' + (it.image ? '' : ' sb-no-image') },
        it.image ? h(Img, { src: it.image, className: 'sb-list-image', alt: it.title }) : null,
        h('div', null,
          h('div', { className: 'sb-list-title' }, it.title),
          it.subtitle ? h('div', { className: 'sb-list-subtitle' }, it.subtitle) : null),
        h('div', { className: 'sb-list-value' }, it.value || ''))))
}

function Images({ b }) {
  return h('section', null, h(Title, { text: b.title }),
    h('div', { className: 'sb-images' }, b.items.map((it, i) =>
      h('figure', { key: i, className: 'sb-image' },
        h(Img, { src: it.url, alt: it.caption }),
        it.caption ? h('figcaption', null, it.caption) : null))))
}

function Tiles({ b }) {
  return h('section', null, h(Title, { text: b.title }),
    h('div', { className: 'sb-tiles' }, b.items.map((it, i) =>
      h(MaybeLink, { key: i, href: it.link, className: 'sb-tile' },
        it.image ? h(Img, { src: it.image, className: 'sb-tile-image', alt: it.title }) : null,
        h('div', { className: 'sb-tile-body' },
          h('div', { className: 'sb-tile-title' }, it.title),
          it.subtitle ? h('div', { className: 'sb-tile-subtitle' }, it.subtitle) : null,
          (it.price || it.meta)
            ? h('div', { className: 'sb-tile-foot' },
                h('span', { className: 'sb-price' }, it.price || ''),
                it.meta ? h('span', { className: 'sb-chip' }, it.meta) : null)
            : null)))))
}

function Table({ b }) {
  const numCol = b.columns.map((_, c) => b.rows.every(r => !r[c] || isNum(r[c])))
  return h('section', { className: 'sb-card sb-table-card' }, h(Title, { text: b.title }),
    h('div', { className: 'sb-table-scroll' },
      h('table', { className: 'sb-table' },
        h('thead', null, h('tr', null, b.columns.map((c, i) => h('th', { key: i, className: numCol[i] ? 'sb-num' : '' }, c)))),
        h('tbody', null, b.rows.map((r, i) =>
          h('tr', { key: i }, b.columns.map((_, c) => h('td', { key: c, className: numCol[c] ? 'sb-num' : '' }, r[c] || ''))))))))
}

function fmt(v, unit) {
  const n = Number.isInteger(v) ? v.toLocaleString('de-DE') : v.toLocaleString('de-DE', { maximumFractionDigits: 2 })
  return unit ? (unit === '€' || unit === 'EUR' ? n + ' €' : n + ' ' + unit) : n
}

function Bars({ b }) {
  const max = Math.max(...b.items.map(it => Math.abs(it.value)), 1)
  return h('section', { className: 'sb-card' }, h(Title, { text: b.title }),
    h('div', { className: 'sb-bars' }, b.items.map((it, i) =>
      h('div', { key: i, className: 'sb-bar-row' },
        h('div', { className: 'sb-bar-label', title: it.label }, it.label),
        h('div', { className: 'sb-bar-track' }, h('div', { className: 'sb-bar-fill', style: { width: Math.max(2, (Math.abs(it.value) / max) * 100) + '%' } })),
        h('div', { className: 'sb-bar-value' }, fmt(it.value, b.unit))))))
}

const RENDER = {
  heading: ({ b }) => h('h4', { className: 'sb-heading' }, b.text),
  text: ({ b }) => h('p', { className: 'sb-text' }, b.text),
  profile: Profile, kpis: Kpis, list: List, images: Images, tiles: Tiles, table: Table, bar_chart: Bars
}

function Board({ id, load }) {
  const [state, setState] = useState({ status: 'loading' })
  useEffect(() => {
    let live = true
    if (!UUID.test(id || '')) { setState({ status: 'error' }); return }
    load(id).then(board => live && setState({ status: 'ok', board }), () => live && setState({ status: 'error' }))
    return () => { live = false }
  }, [id])
  if (state.status === 'loading') return h('div', { className: 'sb-board' }, h('div', { className: 'sb-state' }, 'Board wird geladen'))
  if (state.status === 'error') return h('div', { className: 'sb-board' }, h('div', { className: 'sb-state' }, 'Board nicht gefunden'))
  const board = state.board || {}
  return h('div', { className: 'sb-board', 'data-board-id': id },
    board.title ? h('h3', { className: 'sb-board-title' }, board.title) : null,
    (board.blocks || []).map((b, i) => {
      const C = RENDER[b.type]
      return C ? h(C, { key: i, b }) : null
    }))
}

export default {
  id: ID,
  name: 'sail.black GenUI',
  register(ctx) {
    ctx.rest('/style').then(res => {
      let el = document.getElementById(STYLE_ID)
      if (!el) { el = document.createElement('style'); el.id = STYLE_ID; document.head.appendChild(el) }
      el.textContent = (res && res.css) || ''
    }, () => {})
    ctx.onDispose(() => document.getElementById(STYLE_ID)?.remove())
    const load = id => ctx.rest('/boards/' + id)
    ctx.register({
      id: 'board',
      area: TRANSCRIPT_DIRECTIVE_AREA,
      data: { name: 'sbui', render: ({ attrs }) => jsx(Board, { id: attrs && attrs.id, load }) }
    })
  }
}
