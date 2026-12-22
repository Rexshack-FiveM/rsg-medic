// The panel for medics on duty and for patients. Shows whatever the client sends.
const root = document.getElementById('panel')

function h(tag, cls, ...kids) {
  const el = document.createElement(tag)
  if (cls) el.className = cls
  el.append(...kids)
  return el
}
const list = (x) => (Array.isArray(x) ? x : []) // an empty Lua table can arrive as an object
const row = ([label, value]) => h('div', 'mrow', h('span', '', label), h('b', '', value))

function draw(d) {
  const parts = [h('h1', '', d.title), h('div', 'status', d.status), ...list(d.rows).map(row)]
  if (d.hint) parts.push(h('div', 'hint', d.hint))
  if (list(d.foot).length) parts.push(h('div', 'foot', ...d.foot.map(row)))
  root.className = ['right', 'left', 'top-left', 'top'].includes(d.position) ? d.position : 'right'
  root.replaceChildren(...parts)
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'hide') root.hidden = true
  if (data.action === 'panel') { draw(data); root.hidden = false }
})
