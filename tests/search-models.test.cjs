const test = require('node:test')
const assert = require('node:assert/strict')
const { SearchTorrent, ResourceFilter, resourceSeasons, resourceEpisodes, parseResourceTime, defaultSortAscending } = require('./ark-models.cjs')('SearchModels')

test('搜索字段兼容不同站点，促销过期和 HR 正确解析', () => {
  const item = SearchTorrent.fromJson({ site: 'mt', torrentId: 42, title: '剧 S01E02-04 1080p', subtitle: '第二季',
    size: '1024', seed: '3', leech: '1', saleStatus: 'free', saleExpire: '2026-12-31', is_hr: '1', release_time: '2026/12/01 12:30:00' })
  assert.equal(item.tid, '42')
  assert.equal(item.sale, 'free')
  assert.equal(item.saleExpire, '2026-12-31')
  assert.equal(item.hr, true)
  assert.equal(item.seeders, 3)
  assert.equal(parseResourceTime(item.published), new Date(2026,11,1,12,30).getTime())
  assert.equal(SearchTorrent.fromJson({ sale_status: '', hr: 'true' }).sale, '无优惠')
  assert.equal(SearchTorrent.fromJson({ hr: 'true' }).hr, false)
  assert.equal(SearchTorrent.fromJson({ hr: 'false' }).hr, true)
  assert.equal(SearchTorrent.fromJson({ is_hr: true }).hr, true)
})

test('季集解析支持范围、EP、越界范围及中文文本', () => {
  assert.deepEqual(resourceSeasons('剧 S01 E01', 'S02'), ['S01', 'S02'])
  assert.deepEqual(resourceSeasons('TEST S100'), [])
  assert.deepEqual(resourceEpisodes('剧 S01EP02-04'), ['E02', 'E03', 'E04'])
  assert.deepEqual(resourceEpisodes('E05-E07'), ['E05', 'E06', 'E07'])
  assert.deepEqual(resourceEpisodes('E01-99'), ['E01'])
  assert.deepEqual(resourceEpisodes('E00 E2'), ['E02'])
})

test('排序将空值和零值置后，发布按时间，标题默认升序', () => {
  const make = raw => SearchTorrent.fromJson(raw)
  const items = [make({ title: '乙', size: 0, seeders: 0 }), make({ title: '甲', size: 20, seeders: 2, published: '2026-01-02' }), make({ title: '丙', size: 10, seeders: 1, published: '2026-01-01' })]
  const filter = new ResourceFilter()
  assert.deepEqual(filter.apply(items, '大小', false).map(x => x.title), ['甲', '丙', '乙'])
  assert.deepEqual(filter.apply(items, '做种', false).map(x => x.title), ['甲', '丙', '乙'])
  assert.deepEqual(filter.apply(items, '标题', true).map(x => x.title), ['丙', '乙', '甲'])
  assert.deepEqual(filter.apply(items, '发布', false).map(x => x.title), ['甲', '丙', '乙'])
  assert.equal(defaultSortAscending('标题'), true)
  assert.equal(defaultSortAscending('发布'), false)
})


test('详情链接支持相对路径、模板、镜像及危险链接过滤', () => {
  const { resolveResourceDetail } = require('./ark-models.cjs')('ResourceLink')
  assert.equal(resolveResourceDetail('', 'https://pt.example.com/', 'details.php?id={}', '42'), 'https://pt.example.com/details.php?id=42')
  assert.equal(resolveResourceDetail('https://pt.example.com/details/42', 'https://mirror.example.com/', '', '', ['https://pt.example.com/']), 'https://mirror.example.com/details/42')
  assert.equal(resolveResourceDetail('https://evil.example.net/details/42', 'https://pt.example.com/', '', '', ['https://pt.example.com/']), '')
  assert.equal(resolveResourceDetail('javascript:alert(1)', 'https://pt.example.com/', '', ''), '')
  assert.equal(resolveResourceDetail('', 'https://pt.example.com/', 'detail/{}', ''), '')
})
