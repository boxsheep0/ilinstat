import { copy, browserLanguage } from './language.mjs'

function preferredLanguage() {
  const requested = new URLSearchParams(location.search).get('lang')
  if (Object.hasOwn(copy, requested)) return requested
  try {
    const last = localStorage.getItem('language')
    if (Object.hasOwn(copy, last)) return last
  } catch { /* Storage may be unavailable. */ }
  return browserLanguage(navigator.languages || [navigator.language])
}

const byId = id => document.getElementById(id)
const demo = document.querySelector('.demo')
const language = byId('lang')
const mode = byId('mode')
const audio = byId('audio')
const repo = 'https://github.com/boxsheep0/ilinstat/blob/main/'
const samples = [[12, 54], [39, 62], [77, 74], [99, 89]]
let level = 0
let t

function renderDemo() {
  const index = mode.selectedIndex
  const word = t.words[index][level]
  demo.dataset.level = level
  byId('cpu').textContent = samples[level][0] + '%'
  byId('ram').textContent = samples[level][1] + '%'
  byId('personality').textContent = t.modes[index]
  byId('word').textContent = word
  byId('word').className = index === 5 ? 'cjk' : word.length > 7 ? 'long' : word.length > 5 ? 'medium' : ''
  byId('temperature').textContent = t.levels[level]
  byId('raise').textContent = level === 3 ? t.lower : t.raise
  byId('heat').querySelector('use').setAttribute('href', level === 3 ? '#cool' : '#fire')
}

function renderMusic() {
  const on = !audio.paused
  byId('listen').setAttribute('aria-pressed', on)
  byId('listen').querySelector('use').setAttribute('href', on ? '#stop' : '#note')
  byId('play').textContent = on ? t.stop : t.play
}

function renderLanguage() {
  const key = language.value
  t = copy[key]
  document.documentElement.lang = key
  document.title = 'ilinstat — ' + t.line1 + ' ' + t.line2 + t.punch
  for (const id of ['line1', 'line2', 'punch', 'pitch', 'download', 'free', 'chip', 'warning', 'install', 'demoLabel', 'preview', 'privacy']) {
    byId(id).textContent = t[id]
  }
  byId('locale').textContent = language.selectedOptions[0].textContent
  language.setAttribute('aria-label', t.language)
  mode.setAttribute('aria-label', t.choose)
  demo.setAttribute('aria-label', t.demo)
  byId('guide').href = repo + 'docs/' + t.guide
  byId('close').setAttribute('aria-label', t.close)
  byId('shot').alt = t.alt
  byId('dashboard').href = '/dashboard-' + key + '.jpg'
  const selected = Math.max(mode.selectedIndex, 0)
  mode.replaceChildren(...t.modes.map((name, i) => new Option(name, i)))
  mode.selectedIndex = selected
  renderDemo()
  renderMusic()
}

const panel = byId('panel')
byId('dashboard').addEventListener('click', event => {
  if (!panel.showModal || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
  event.preventDefault()
  byId('shot').src = byId('dashboard').href
  panel.showModal()
})
panel.addEventListener('click', event => {
  if (event.target === panel) panel.close()
})

language.value = preferredLanguage()
renderLanguage()
language.addEventListener('change', () => {
  renderLanguage()
  try { localStorage.setItem('language', language.value) } catch {}
  const url = new URL(location.href)
  url.searchParams.set('lang', language.value)
  history.replaceState(null, '', url)
})
mode.addEventListener('change', renderDemo)
byId('heat').addEventListener('click', () => {
  level = (level + 1) % samples.length
  renderDemo()
})

audio.addEventListener('playing', renderMusic)
audio.addEventListener('pause', renderMusic)
audio.addEventListener('ended', renderMusic)
byId('listen').addEventListener('click', async () => {
  if (!audio.paused) {
    audio.pause()
    audio.currentTime = 0
  } else {
    try { await audio.play() }
    catch { byId('play').textContent = t.retry }
  }
})
