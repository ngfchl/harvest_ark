const test = require('node:test')
const assert = require('node:assert/strict')
const load = require('./ark-models.cjs')
class HttpError extends Error {
  constructor(code, detail) { super(detail); this.detail = detail }
}
function serviceFor(post) {
  const Service = require('./ark-service.cjs')('TorrentPushService', { post, HttpError })
  return new Service()
}
const { Downloader, SiteInfo } = load('Models')
const { SearchTorrent } = load('SearchModels')
const { DownloadCategory, PushSource, PushReport, TorrentPush, pushGroups, pushMessage, tagNames } = load('TorrentPush')

function site(id, code, name, nickname = '') {
  const value = new SiteInfo()
  Object.assign(value, { id, site: code, name, nickname })
  return value
}
function resource(siteId, tid, fields = {}) {
  const value = new SearchTorrent()
  Object.assign(value, { siteId, tid, title: '资源 ' + tid }, fields)
  return value
}
function downloader(clientType = 'qbittorrent') {
  const value = new Downloader()
  Object.assign(value, { id: '2', name: '隔离下载器', clientType, isActive: true })
  return value
}
function source(siteId, tid, url = '') {
  return PushSource.result(resource(siteId, tid, { url }), [site(5, 'MTeam', '甲站', 'M-Team'), site(6, 'StationB', '乙站')])
}
function response(rows, failures = []) {
  return { files: rows.length, urls: 0, failed: [],
    items: rows.map(row => ({ item: row.bySite ? row.tid : row.input, torrent_id: row.bySite ? row.tid : '',
      status: failures.includes(row.tid || row.input) ? '下载失败' : '推送成功' })) }
}
const deferred = () => Promise.withResolvers()

test('双站同编号按站点区分，MTeam 编号及别名生成链接，数字站点标识可解析', () => {
  const sites = [site(5, 'MTeam', '甲站', 'M-Team'), site(6, 'StationB', '乙站')]
  const a = PushSource.result(resource('5', '12', { url: 'https://pt.example/download?id=12' }), sites)
  const b = PushSource.result(resource('StationB', '12', { url: 'https://b.example/download/12.torrent' }), sites)
  const c = PushSource.result(resource('M-Team', '14', { url: 'https://mt.example/download?token=old' }), sites)
  assert.equal(a.site, 'MTeam')
  assert.equal(b.site, 'StationB')
  assert.equal(c.site, 'MTeam')
  assert.equal(c.mandatory, true)
  assert.notEqual(a.key, b.key)
  const groups = pushGroups([a, b, c, a])
  assert.deepEqual(groups.map(group => group.map(row => row.tid)), [['12', '14'], ['12']])
  assert.deepEqual(new TorrentPush().payload(true, groups[0]), {
    is_paused: false, site_id: 'MTeam', ids: ['12', '14'], is_skip_checking: false,
    use_auto_torrent_management: false, is_sequential_download: false, content_layout: 'Original'
  })
  assert.throws(() => new TorrentPush().payload(true, [a, b]), /来源/)
})

test('签名 HTTP 地址和磁力原样推送，MTeam 签名地址仍按站点生成', () => {
  const sites = [site(5, 'MTeam', '甲站'), site(6, 'StationB', '乙站')]
  const signed = 'https://b.example/download?id=12&token=secret'
  const magnet = 'magnet:?xt=urn:btih:000000000000000000000000000000000000000d'
  const direct = PushSource.result(resource('6', '12', { url: signed, cookie: 'private' }), sites)
  const mt = PushSource.result(resource('MTeam', '12', { url: signed }), sites)
  const magnetRow = PushSource.manual(magnet, sites[1])[0]
  assert.equal(direct.bySite, false)
  assert.equal(mt.bySite, true)
  assert.equal(magnetRow.bySite, false)
  assert.deepEqual(new TorrentPush().payload(false, [direct]).urls, [signed])
  assert.deepEqual(new TorrentPush().payload(false, [magnetRow]).urls, [magnet])
  assert.equal('cookie' in new TorrentPush().payload(false, [direct]), false)
  assert.doesNotMatch(pushMessage('失败 ' + signed), /secret/)
})

test('手动链接和编号支持多行、数字列表及链接标点，重复和无效输入不会形成请求', () => {
  const magnet = 'magnet:?xt=urn:btih:000000000000000000000000000000000000000d'
  const signed = 'https://pt.example/file.torrent?a=1,2&token=kept'
  const direct = PushSource.manual(`${signed};${magnet}`)
  assert.deepEqual(direct.map(row => row.input), [signed, magnet])
  assert.deepEqual(PushSource.manual('125,126；125').map(row => row.problem), [
    '请输入下载链接，或选择站点后填写种子编号',
    '请输入下载链接，或选择站点后填写种子编号'
  ])
  const manualSite = site(5, 'MTeam', '甲站', 'M-Team')
  const rows = PushSource.manual('125;126,125', manualSite)
  assert.deepEqual(rows.map(row => row.tid), ['125', '126'])
  assert.equal(rows[0].site, 'MTeam')
  assert.equal(rows[0].bySite, true)
  for (const invalid of ['125', 'javascript:alert(1)', 'https://', 'magnet:?dn=filename', 'https://pt.example/detail?id=12']) {
    assert.ok(PushSource.manual(invalid)[0].problem, invalid)
  }
  assert.throws(() => pushGroups([]), /选择/)
})

test('分类和标签兼容字典及数组，忽略空项并去重', () => {
  assert.deepEqual(DownloadCategory.parse({ tv: { name: '剧集', savePath: '/tv' }, movie: '/film' }).map(row => [row.name, row.path]),
    [['剧集', '/tv'], ['movie', '/film']])
  assert.deepEqual(DownloadCategory.parse([{ name: '剧集', save_path: '/tv' }, 'movie']).map(row => row.name), ['剧集', 'movie'])
  assert.deepEqual(tagNames([{ name: 'A' }, { tag: 'B' }, 'A', null]), ['A', 'B'])
  const draft = new TorrentPush()
  Object.assign(draft, { savePath: ' /tv ', category: '剧集', tags: 'A, A，B', rename: '新名', paused: true })
  const row = source('6', '12', 'https://b.example/download?token=kept')
  assert.deepEqual(draft.payload(true, [row]), {
    is_paused: true, is_skip_checking: false, urls: ['https://b.example/download?token=kept'], save_path: '/tv',
    category: '剧集', rename: '新名', tags: ['A', 'B'], use_auto_torrent_management: false,
    is_sequential_download: false, content_layout: 'Original'
  })
  assert.deepEqual(draft.payload(false, [row]), { is_paused: true, urls: ['https://b.example/download?token=kept'], save_path: '/tv', category: '剧集', tags: ['A', 'B'] })
})

test('逐项结果优先于回退下载错误，缺项、矛盾和后台接受均保留待确认', () => {
  const rows = [source('5', '12'), source('5', '13')]
  const report = new PushReport()
  report.accept(rows, { failed: ['文件下载失败'], items: [
    { item: '12', torrent_id: '', status: '推送成功' },
    { item: '13', torrent_id: '', status: '下载失败', message: 'https://pt.example/?token=secret' }
  ] })
  assert.deepEqual(report.confirmed, [rows[0].key])
  assert.equal(report.issues.length, 1)
  assert.doesNotMatch(report.issues[0], /secret/)
  for (const value of [null, [], {}, { ok: true }, { files: 2, urls: 0, success: false },
    { pushed: true, items: [{ item: '12', status: '推送成功' }, { item: '12', status: '推送成功' }] },
    { background: true, items: response(rows).items }, { files: 'NaN', urls: 0 }]) {
    const result = new PushReport()
    result.accept(rows, value)
    assert.deepEqual(result.confirmed, [])
    assert.ok(result.issues.length)
  }
  const single = new PushReport()
  single.accept(rows.slice(0, 1), { ok: true, failed: [] })
  assert.deepEqual(single.confirmed, [rows[0].key])
})

test('批量失败后只重试失败项，保留原表单和已确认结果，双击不能并发', async () => {
  const rows = [source('5', '12'), source('6', '12')]
  const draft = new TorrentPush()
  Object.assign(draft, { category: '剧集', savePath: '/tv', tags: 'A', rename: '保留' })
  const before = JSON.stringify(draft)
  const sent = []
  const api = serviceFor(async (path, body) => {
    sent.push([path, body])
    if (body.site_id === 'StationB' && sent.length === 2) return response([rows[1]], ['12'])
    return response(body.site_id === 'MTeam' ? [rows[0]] : [rows[1]])
  })
  const target = downloader()
  const first = await api.submit(target, draft, rows, () => {})
  assert.deepEqual(first.confirmed, [rows[0].key])
  assert.equal(first.issues.length, 1)
  assert.equal(JSON.stringify(draft), before)
  const gate = deferred()
  const entered = deferred()
  const pending = serviceFor(async () => { entered.resolve(); return gate.promise })
  const progress = () => {}
  const task = pending.submit(target, draft, [rows[1]], progress)
  await entered.promise
  await assert.rejects(pending.submit(target, draft, [rows[1]], progress), /重复/)
  gate.resolve(response([rows[1]]))
  await task
  const retried = await serviceFor(async (path, body) => { sent.push([path, body]); return response([rows[1]]) })
    .submit(target, draft, rows.filter(row => !first.confirmed.includes(row.key)), progress)
  assert.deepEqual(retried.confirmed, [rows[1].key])
  assert.equal(sent.length, 3)
  assert.equal(sent[2][1].tid, '12')
  assert.equal(sent[2][1].site_id, 'StationB')
  assert.equal('rename' in sent[0][1], false)
  assert.equal(sent[2][1].rename, '保留')
  assert.equal(JSON.stringify(draft), before)
})

test('取消后等待中的响应不交付，也不发送下一站', async () => {
  const gate = deferred(), entered = deferred()
  const api = serviceFor(async () => { entered.resolve(); return gate.promise })
  const rows = [source('5', '12'), source('6', '12')]
  let updates = 0
  const task = api.submit(downloader(), new TorrentPush(), rows, () => updates++)
  await entered.promise
  api.cancel()
  gate.resolve(response([rows[0]]))
  const report = await task
  assert.equal(updates, 0)
  assert.deepEqual(report.confirmed, [])
  assert.deepEqual(report.issues, [])
  await assert.rejects(api.submit(downloader(), new TorrentPush(), rows, () => {}), /重复/)
})

test('参数错误时不发请求，网络错误隐藏链接，未启用目标拒绝', async () => {
  let sent = 0
  const api = serviceFor(async () => { sent++; throw Error('https://pt.example/?token=secret') })
  const target = downloader()
  await assert.rejects(api.submit(target, new TorrentPush(), [], () => {}), /选择/)
  const invalid = PushSource.manual('125')[0]
  await assert.rejects(api.submit(target, new TorrentPush(), [invalid], () => {}), /编号/)
  await assert.rejects(api.submit({ ...target, isActive: false }, new TorrentPush(), [source('5', '12')], () => {}), /启用/)
  assert.equal(sent, 0)
  const report = await api.submit(target, new TorrentPush(), [source('5', '12')], () => {})
  assert.equal(sent, 1)
  assert.deepEqual(report.confirmed, [])
  assert.equal(report.issues.length, 1)
  assert.doesNotMatch(report.issues[0], /secret/)
})
