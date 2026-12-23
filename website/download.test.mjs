import test from 'node:test'
import assert from 'node:assert/strict'
import worker, { assetURL } from './download.mjs'

const root = 'https://github.com/boxsheep0/ilinstat/releases/'
const name = 'ilinstat-2.11.3-macOS-universal.zip'
const asset = { name, state: 'uploaded' }
const example = { tag_name: 'v2.11.3', assets: [{ name: name + '.sha256' }, asset] }

test('match the universal app for the version released on GitHub', () => {
  assert.equal(assetURL(example), root + 'download/v2.11.3/' + name)
})

test('use the releases page for incomplete, inconsistent, or non-final releases', () => {
  for (const fields of [
    { tag_name: 'v3.0.0' }, { tag_name: 'v2.11.3-beta' }, { draft: true },
    { prerelease: true }, { assets: [] }, { assets: [{ name, state: 'new' }] }
  ]) assert.equal(assetURL({ ...example, ...fields }), root + 'latest')
})

test('an unavailable API does not break downloads', async t => {
  t.mock.method(globalThis, 'fetch', async () => { throw Error('unavailable') })
  const response = await worker.fetch(new Request('https://stat.ilin.app/download'))
  assert.equal(response.status, 302)
  assert.equal(response.headers.get('location'), root + 'latest')
})

test('unknown URLs and writes do not trigger downloads', async () => {
  const response = await worker.fetch(new Request('https://stat.ilin.app/missing'))
  assert.equal(response.status, 404)
  const post = await worker.fetch(new Request('https://stat.ilin.app/download', {method:'POST'}))
  assert.equal(post.status, 405)
})
