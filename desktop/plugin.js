// Harbor Market: the desktop half. Draws ::sbui{id="..."} boards stored by the sb_board tool.
// Plain ESM, no build step. Styles live in board.css and are served by dashboard/plugin_api.py.
//
// Layout model: a board is one framed canvas. Every block is a section with an optional title ABOVE its
// content, so all titles and all content share the board's single left edge. The canvas scrolls in place
// once it is taller than 70vh, with a visible scrollbar and a fade that shows there is more below.
import { TRANSCRIPT_DIRECTIVE_AREA } from '@hermes/plugin-sdk'
import { useEffect, useRef, useState } from 'react'
import { jsx, jsxs } from 'react/jsx-runtime'

const ID = 'harbor-market'
const STYLE_ID = 'harbor-market-css'
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

const h = (tag, props, ...children) => {
  const { key, ...rest } = props || {}
  const kids = children.flat().filter(c => c !== null && c !== undefined && c !== false)
  return kids.length > 1 ? jsxs(tag, { ...rest, children: kids }, key) : jsx(tag, { ...rest, children: kids[0] }, key)
}

const isNum = v => typeof v === 'string' && /^[-+]?[€$]?\s?[\d.,]+\s?(%|€|EUR)?$/.test(v.trim())

// One wrapper for every block: title above, content below, same left edge for all.
function Block({ title, kind, children }) {
  return h('section', { className: 'sb-block sb-block-' + kind },
    title ? h('div', { className: 'sb-block-title' }, title) : null,
    children)
}

function Img({ src, className, alt }) {
  const [broken, setBroken] = useState(false)
  if (!src || broken) return h('div', { className: className + ' sb-img-missing', 'aria-hidden': true })
  return h('img', { src, className, alt: alt || '', decoding: 'async', referrerPolicy: 'no-referrer', onError: () => setBroken(true) })
}

function MaybeLink({ href, className, children }) {
  return href
    ? h('a', { href, className, target: '_blank', rel: 'noopener noreferrer' }, children)
    : h('div', { className }, children)
}

// Rows of cards (images, tiles, KPIs, profile stats). They never wrap: when there are more cards than fit
// (3 for images and tiles, 4 for KPIs), the row scrolls sideways in place with snap per card and an edge fade.
function Row({ cols, children }) {
  const ref = useRef(null)
  const wrap = useRef(null)
  const [edge, setEdge] = useState('')
  const [pos, setPos] = useState({ first: 1, last: 1, over: false })
  const items = Array.isArray(children) ? children : [children]
  const n = items.length
  const step = () => {
    const el = (wrap.current ? wrap.current.querySelector('.sb-row') : ref.current)
    const c = el && el.children[0]
    return c ? c.getBoundingClientRect().width + (parseFloat(getComputedStyle(el).columnGap) || 0) : 200
  }
  const go = dir => { const el = (wrap.current ? wrap.current.querySelector('.sb-row') : ref.current); if (el) el.scrollBy({ left: dir * step(), behavior: 'smooth' }) }
  useEffect(() => {
    const wrapEl = wrap.current
    if (!wrapEl) return
    const row = () => wrapEl.querySelector('.sb-row')
    const check = () => {
      const el = row()
      if (!el) return
      const over = el.scrollWidth - el.clientWidth > 2
      const left = el.scrollLeft > 2
      const right = el.scrollWidth - el.scrollLeft - el.clientWidth > 2
      setEdge(left && right ? ' sb-more-left sb-more-right' : left ? ' sb-more-left' : right ? ' sb-more-right' : '')
      const c = el.children[0]
      const st = c ? c.getBoundingClientRect().width + (parseFloat(getComputedStyle(el).columnGap) || 0) : 200
      const first = Math.min(n, Math.round(el.scrollLeft / st) + 1)
      const visible = Math.max(1, Math.round((el.clientWidth + (parseFloat(getComputedStyle(el).columnGap) || 0)) / st))
      const last = right ? Math.min(n, first + visible - 1) : n
      setPos(p => (p.first === first && p.last === last && p.over === over) ? p : { first, last, over })
    }
    // A mostly vertical wheel scrolls the board, not the row, so the board never gets stuck over a row.
    // Shift plus wheel and a sideways trackpad swipe scroll the row.
    const wheel = e => {
      const el = row()
      if (!el) return
      if (e.shiftKey && Math.abs(e.deltaY) > Math.abs(e.deltaX)) {
        el.scrollLeft += e.deltaMode === 1 ? e.deltaY * 16 : e.deltaY
        e.preventDefault()
        return
      }
      if (Math.abs(e.deltaY) <= Math.abs(e.deltaX)) return
      const board = el.closest('.sb-scroll')
      if (!board) return
      board.scrollTop += e.deltaMode === 1 ? e.deltaY * 16 : e.deltaY
      e.preventDefault()
    }
    const key = e => { if (e.key === 'ArrowRight') { go(1); e.preventDefault() } else if (e.key === 'ArrowLeft') { go(-1); e.preventDefault() } }
    const onScroll = () => check()
    check()
    const t1 = setTimeout(check, 250), t2 = setTimeout(check, 1200)
    wrapEl.addEventListener('scroll', onScroll, { passive: true, capture: true })
    wrapEl.addEventListener('wheel', wheel, { passive: false })
    wrapEl.addEventListener('keydown', key)
    const ro = typeof ResizeObserver === 'function' ? new ResizeObserver(check) : null
    if (ro) { ro.observe(wrapEl); const r0 = row(); if (r0) ro.observe(r0) }
    wrapEl.querySelectorAll('img').forEach(img => img.addEventListener('load', check))
    return () => { wrapEl.removeEventListener('scroll', onScroll, { capture: true }); wrapEl.removeEventListener('wheel', wheel); wrapEl.removeEventListener('keydown', key); ro && ro.disconnect(); clearTimeout(t1); clearTimeout(t2) }
  }, [n])
  const counter = pos.first === pos.last ? pos.first + ' / ' + n : pos.first + ' bis ' + pos.last + ' von ' + n
  return h('div', { ref: wrap, className: 'sb-row-wrap' + edge + (pos.over ? ' sb-row-overflow' : '') },
    pos.over ? h('div', { className: 'sb-row-count', 'aria-live': 'polite' }, counter) : null,
    h('div', { className: 'sb-row-stage' },
    h('div', { ref, className: 'sb-row sb-row-' + cols, tabIndex: 0 }, children),
    pos.over ? h('button', { type: 'button', className: 'sb-arrow sb-arrow-prev', 'aria-label': 'Zurück', onClick: () => go(-1) },
      h('svg', { viewBox: '0 0 24 24', width: 18, height: 18, 'aria-hidden': true }, h('path', { d: 'M15 5l-7 7 7 7', fill: 'none', stroke: 'currentColor', strokeWidth: 2.2, strokeLinecap: 'round', strokeLinejoin: 'round' }))) : null,
    pos.over ? h('button', { type: 'button', className: 'sb-arrow sb-arrow-next', 'aria-label': 'Weiter', onClick: () => go(1) },
      h('svg', { viewBox: '0 0 24 24', width: 18, height: 18, 'aria-hidden': true }, h('path', { d: 'M9 5l7 7-7 7', fill: 'none', stroke: 'currentColor', strokeWidth: 2.2, strokeLinecap: 'round', strokeLinejoin: 'round' }))) : null,
    ),
    pos.over && n <= 12 ? h('div', { className: 'sb-dots', 'aria-hidden': true }, items.map((_, i) => h('span', { key: i, className: 'sb-dot' + (i + 1 === pos.first ? ' sb-dot-on' : '') }))) : null)
}

function Profile({ b }) {
  const initials = (b.name || '?').split(/\s+/).map(w => w[0]).slice(0, 2).join('')
  return h(Block, { kind: 'profile', title: b.title },
    h('div', { className: 'sb-card sb-profile' },
      h('div', { className: 'sb-profile-head' },
        b.avatar
          ? h(Img, { src: b.avatar, className: 'sb-avatar', alt: b.name })
          : h('div', { className: 'sb-avatar sb-avatar-fallback' }, initials),
        h('div', { className: 'sb-profile-id' },
          h('div', { className: 'sb-profile-name' }, b.link ? h('a', { href: b.link, className: 'sb-link', target: '_blank', rel: 'noopener noreferrer' }, b.name) : b.name),
          b.headline ? h('div', { className: 'sb-profile-headline' }, b.headline) : null,
          b.location ? h('div', { className: 'sb-chips' }, h('span', { className: 'sb-chip' }, b.location)) : null)),
      b.bio ? h('p', { className: 'sb-profile-bio' }, b.bio) : null),
    b.stats && b.stats.length
      ? h(Row, { cols: 4 }, b.stats.map((s, i) =>
          h('div', { key: i, className: 'sb-card sb-metric' },
            h('div', { className: 'sb-metric-label' }, s.label),
            h('div', { className: 'sb-metric-value' }, s.value))))
      : null)
}

function Kpis({ b }) {
  return h(Block, { kind: 'kpis', title: b.title },
    h(Row, { cols: 4 }, b.items.map((it, i) =>
      h('div', { key: i, className: 'sb-card sb-metric' },
        h('div', { className: 'sb-metric-label' }, it.label),
        h('div', { className: 'sb-metric-value' + (/^[\s\d.,%€$+\-:/]*\d[\s\d.,%€$+\-:/a-zA-Z]{0,8}$/.test(String(it.value)) ? '' : ' sb-metric-word') }, it.value),
        it.hint ? h('div', { className: 'sb-metric-hint' }, it.hint) : null))))
}

function List({ b }) {
  return h(Block, { kind: 'list', title: b.title },
    h('div', { className: 'sb-card sb-flush' }, b.items.map((it, i) =>
      h(MaybeLink, { key: i, href: it.link, className: 'sb-list-row' + (it.image ? '' : ' sb-no-image') },
        it.image ? h(Img, { src: it.image, className: 'sb-list-image', alt: it.title }) : null,
        h('div', { className: 'sb-list-text' },
          h('div', { className: 'sb-list-title' }, it.title),
          it.subtitle ? h('div', { className: 'sb-list-subtitle' }, it.subtitle) : null),
        h('div', { className: 'sb-list-value' }, it.value || '')))))
}

function Images({ b }) {
  return h(Block, { kind: 'images', title: b.title },
    h(Row, { cols: 3 }, b.items.map((it, i) =>
      h('figure', { key: i, className: 'sb-card sb-flush sb-image' },
        h(Img, { src: it.url, className: 'sb-photo', alt: it.caption }),
        it.caption ? h('figcaption', null, it.caption) : null))))
}

function Tiles({ b }) {
  const anyImage = b.items.some(it => it.image)
  return h(Block, { kind: 'tiles', title: b.title },
    h(Row, { cols: 3 }, b.items.map((it, i) =>
      h(MaybeLink, { key: i, href: it.link, className: 'sb-card sb-flush sb-tile' },
        it.image ? h(Img, { src: it.image, className: 'sb-photo', alt: it.title }) : (anyImage ? h('div', { className: 'sb-photo sb-img-missing' }) : null),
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
  return h(Block, { kind: 'table', title: b.title },
    h('div', { className: 'sb-card sb-flush sb-table-scroll' },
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
  return h(Block, { kind: 'bars', title: b.title },
    h('div', { className: 'sb-card sb-bars' }, b.items.map((it, i) =>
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

// The canvas: tracks whether there is more content below, so the fade and the hint show only then.
function Canvas({ id, board }) {
  const ref = useRef(null)
  const [more, setMore] = useState(false)
  useEffect(() => {
    const el = ref.current
    if (!el) return
    const check = () => setMore(el.scrollHeight - el.scrollTop - el.clientHeight > 4)
    check()
    el.addEventListener('scroll', check, { passive: true })
    const ro = typeof ResizeObserver === 'function' ? new ResizeObserver(check) : null
    if (ro) { ro.observe(el); for (const c of el.children) ro.observe(c) }
    el.querySelectorAll('img').forEach(img => img.addEventListener('load', check))
    return () => { el.removeEventListener('scroll', check); ro && ro.disconnect() }
  }, [board])
  return h('div', { className: 'sb-board' + (more ? ' sb-has-more' : ''), 'data-board-id': id },
    h('div', { ref, className: 'sb-scroll', tabIndex: 0 },
      board.title ? h('div', { className: 'sb-board-title' }, board.title) : null,
      (board.blocks || []).map((b, i) => {
        const C = RENDER[b.type]
        return C ? h(C, { key: i, b }) : null
      })),
    h('div', { className: 'sb-more', 'aria-hidden': true }, h('span', null, 'Weiter scrollen')))
}

function Board({ id, load }) {
  const [state, setState] = useState({ status: 'loading' })
  useEffect(() => {
    let live = true
    if (!UUID.test(id || '')) { setState({ status: 'error' }); return }
    load(id).then(board => live && setState({ status: 'ok', board }), () => live && setState({ status: 'error' }))
    return () => { live = false }
  }, [id])
  if (state.status === 'loading') return h('div', { className: 'sb-board sb-board-state' }, h('div', { className: 'sb-state' }, 'Board wird geladen'))
  if (state.status === 'error') return h('div', { className: 'sb-board sb-board-state' }, h('div', { className: 'sb-state' }, 'Board nicht gefunden'))
  return h(Canvas, { id, board: state.board || {} })
}

export default {
  id: ID,
  name: 'Harbor Market',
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
