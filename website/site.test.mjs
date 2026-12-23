import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { browserLanguage, copy } from './public/language.mjs'

const read = file => readFileSync(new URL(file, import.meta.url), 'utf8')
const index = read('public/index.html')
const latest = 'https://github.com/boxsheep0/ilinstat/releases/latest'

test('download opens the release page, including the old /download shortcut', () => {
  const link = index.match(/<a class="download"[^>]*>/)[0]
  assert.ok(link.includes('href="' + latest + '"'))
  assert.doesNotMatch(link, /\sdownload\b/)
  assert.equal(read('public/_redirects').trim(), '/download ' + latest + ' 302')
})

test('browser preferences select the first supported language', () => {
  for (const code of ['zh-HK','zh-TW','zh-MO','zh-Hant-CN','yue-HK']) {
    assert.equal(browserLanguage([code]), 'zh-Hant')
  }
  for (const code of ['zh-CN','zh-SG','zh-Hans-HK']) {
    assert.equal(browserLanguage([code]), 'zh-Hans')
  }
  assert.equal(browserLanguage(['fr','en-US','zh-TW']), 'en')
  assert.equal(browserLanguage(['fr','zh-HK','en-US']), 'zh-Hant')
  assert.equal(browserLanguage(['ja']), 'en')
})

for (const [key, lang] of Object.entries(copy)) {
  test(key + ' demo matches the published seven personalities and four heat levels', () => {
    const suffix = key === 'en' ? '' : '.' + key
    const readme = read('../README' + suffix + '.md')
    const rows = readme.split('\n').filter(line => line.startsWith('| '))
      .map(line => line.split('|').slice(1, -1).map(cell => cell.trim()))
    assert.deepEqual(lang.levels, rows[0].slice(1))
    assert.equal(lang.modes.length, 7)
    assert.deepEqual(lang.modes, rows.slice(2).map(row => row[0]))
    assert.deepEqual(lang.words, rows.slice(2).map(row => row.slice(1)))
    assert.ok(readme.includes('https://stat.ilin.app/?lang=' + key))
    assert.ok(lang.download.includes('GitHub'))
  })
}
