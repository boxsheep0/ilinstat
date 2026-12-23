const repo = 'boxsheep0/ilinstat'
const latest = 'https://github.com/' + repo + '/releases/latest'

export function assetURL(release) {
  const tag = release.tag_name
  if (release.draft || release.prerelease || !/^v\d+\.\d+\.\d+$/.test(tag)) return latest
  const name = 'ilinstat-' + tag.slice(1) + '-macOS-universal.zip'
  if (!release.assets.some(a => a.name === name && a.state === 'uploaded')) return latest
  return 'https://github.com/' + repo + '/releases/download/' + tag + '/' + name
}

export default {
  async fetch(request) {
    if (new URL(request.url).pathname !== '/download') return new Response('404', {status: 404})
    if (!['GET', 'HEAD'].includes(request.method)) {
      return new Response(null, {status: 405, headers: { Allow: 'GET, HEAD' }})
    }
    let location = latest
    try {
      const release = await fetch('https://api.github.com/repos/' + repo + '/releases/latest', {
        headers: { 'User-Agent': 'ilinstat-site', Accept: 'application/vnd.github+json' },
        cf: { cacheEverything: true, cacheTtlByStatus: { 200: 300, '400-599': 0 } },
        signal: AbortSignal.timeout(3500)
      })
      if (release.ok) location = assetURL(await release.json())
    } catch {
      // A release can be visible before its ZIP has finished uploading.
    }
    return Response.redirect(location, 302)
  }
}
