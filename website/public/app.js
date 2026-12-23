const copy = {
  en: {
    line1: 'Your Mac', line2: 'speaks ', punch: 'cat.',
    pitch: 'CPU, RAM, and heat in your menu bar. Pick one of seven personalities and find out what your Mac really thinks of those 47 tabs.',
    download: 'Download for Mac', free: 'Free · macOS 13+', chip: 'Apple silicon & Intel',
    warning: 'Not notarized by Apple.', install: 'Installation guide',
    demoLabel: 'Demo only. No Macs were harmed.', preview: 'See the dashboard', privacy: 'Privacy', close: 'Close', alt: 'ilinstat menu bar dashboard with CPU and memory breakdowns and each top five process list.',
    play: 'Play a song made of RAM', stop: 'Stop the music box', retry: 'Try playing again',
    raise: 'Heat it up', lower: 'Cool it down', language: 'Language', choose: 'Personality', demo: 'Thermal demo',
    levels: ['Normal', 'Warm', 'Hot', 'Critical'],
    modes: ['Cat Mode', 'Everything Is Fine', 'Steakhouse', 'After Dark', 'Corporate Life', 'Hong Kong Edition', 'This Is Fine'],
    words: [
      ['Meow', 'Meoow', 'Meooow', 'MEOWWW!'],
      ['Fine', 'Fine.', 'FINE.', 'FIRE!'],
      ['Rare', 'Medium', 'Well Done', 'Charcoal'],
      ['Oh', 'Ohh', 'OHHH', 'SAFEWORD!'],
      ['Idle', 'Busy', 'Burnout', 'I QUIT'],
      ['hea緊', '忙緊', '頂唔緊', '屌！'],
      ['This', 'Is', 'Fine', '🔥']
    ],
    guide: 'GUIDE.md#install'
  },
  'zh-Hant': {
    line1: '你的 Mac', line2: '會說', punch: '貓語。',
    pitch: '在選單列看 CPU、記憶體和熱況。七款性格，七種嫌你開了 47 個分頁的方式。',
    download: '下載 Mac 版', free: '免費 · macOS 13+', chip: 'Apple 晶片及 Intel',
    warning: '未經 Apple 公證。', install: '安裝指南',
    demoLabel: '純屬示範，沒有 Mac 在演出中受傷。', preview: '看看主面板', privacy: '隱私政策', close: '關閉', alt: 'ilinstat 主面板，顯示 CPU、記憶體用量和各自前五名的程序。',
    play: '聽一首 RAM 寫的歌', stop: '停止八音盒', retry: '再試一次',
    raise: '加點熱', lower: '快降溫', language: '語言', choose: '熱況性格', demo: '熱況試玩',
    levels: ['正常', '微熱', '高熱', '過熱'],
    modes: ['貓語', '嘴硬', '牛扒', '少兒不宜', '打工仔', '香港人', '網絡迷因'],
    words: [
      ['咪', '喵', '老吳', '內個'],
      ['沒事', '真沒事', '我沒…', '救命！'],
      ['三成熟', '五成熟', '全熟', '炭'],
      ['嗯', '嗯嗯', '啊啊啊', '安全詞！'],
      ['扮工', '開工', 'OT', '唔撈啦！'],
      ['hea緊', '忙緊', '頂唔緊', '屌！'],
      ['問題不大', '問題不小', '問題很大', '寄']
    ],
    guide: 'GUIDE.zh-Hant.md#安裝'
  },
  'zh-Hans': {
    line1: '你的 Mac', line2: '会说', punch: '猫语。',
    pitch: '在菜单栏看 CPU、内存和发热状态。七款个性，七种吐槽你开了 47 个标签页的方式。',
    download: '下载 Mac 版', free: '免费 · macOS 13+', chip: 'Apple 芯片和 Intel',
    warning: '未经 Apple 公证。', install: '安装指南',
    demoLabel: '仅供演示，没有 Mac 在演出中受伤。', preview: '看看主面板', privacy: '隐私政策', close: '关闭', alt: 'ilinstat 主面板，显示 CPU、内存用量和各自前五名的进程。',
    play: '听一首 RAM 写的歌', stop: '停止八音盒', retry: '再试一次',
    raise: '加点热', lower: '快降温', language: '语言', choose: '发热个性', demo: '发热演示',
    levels: ['正常', '微热', '高热', '过热'],
    modes: ['猫语', '嘴硬', '牛扒', '少儿不宜', '打工仔', '香港人', '网络迷因'],
    words: [
      ['咪', '喵', '老吳', '內個'],
      ['没事', '真没事', '我没…', '救命！'],
      ['三分熟', '五分熟', '全熟', '炭'],
      ['嗯', '嗯嗯', '啊啊啊', '安全词！'],
      ['摸魚中', '搬磚中', '996', '007！'],
      ['hea緊', '忙緊', '頂唔緊', '屌！'],
      ['问题不大', '问题不小', '问题很大', '寄']
    ],
    guide: 'GUIDE.zh-Hans.md#安装'
  }
}

function preferredLanguage() {
  const requested = new URLSearchParams(location.search).get('lang')
  if (Object.hasOwn(copy, requested)) return requested
  try {
    const last = localStorage.getItem('language')
    if (Object.hasOwn(copy, last)) return last
  } catch { /* Storage may be unavailable. */ }
  for (const code of navigator.languages || [navigator.language]) {
    if (/^en\b/i.test(code)) return 'en'
    if (/^(zh|yue)\b/i.test(code)) {
      return /^(yue|zh-(Hant|TW|HK|MO))\b/i.test(code) ? 'zh-Hant' : 'zh-Hans'
    }
  }
  return 'en'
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
