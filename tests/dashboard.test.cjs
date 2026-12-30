const test = require('node:test')
const assert = require('node:assert/strict')
const model = require('./ark-models.cjs')
const { DashboardLayout, OVERVIEW_METRICS, CHART_METRICS, accountAge } = model('DashboardLayout')
const { DashboardData } = model('Dashboard')

test('仪表盘布局兼容旧偏好并保留指标、排序和趋势周期', () => {
  const layout = new DashboardLayout({
    order: ['trend', 'unknown', 'overview'],
    hidden: ['overview', 'unknown'],
    metrics: ['totalUploaded', 'bad', 'totalUploaded'],
    chartMetrics: ['download'],
    trendDays: 30,
    count: 26
  })
  assert.deepEqual(layout.order.slice(0, 3), ['trend', 'overview', 'designation'])
  assert.deepEqual(layout.visible().slice(0, 3), ['trend', 'designation', 'server'])
  assert.deepEqual(layout.metrics, ['totalUploaded'])
  assert.deepEqual(layout.chartMetrics, ['download'])
  assert.equal(layout.trendDays, 30)
  assert.equal(layout.count, 26)
  assert.equal(layout.metricVisible('totalUploaded'), true)
  assert.equal(layout.metricVisible('totalDownloaded'), false)
  assert.equal(layout.chartMetricVisible('download'), true)
  assert.equal(layout.chartMetricVisible('upload'), false)
})

test('非法或空指标列表恢复为完整默认值', () => {
  const layout = new DashboardLayout({ metrics: ['bad'], chartMetrics: [], trendDays: 2 })
  assert.deepEqual(layout.metrics, Object.keys(OVERVIEW_METRICS))
  assert.deepEqual(layout.chartMetrics, Object.keys(CHART_METRICS))
  assert.equal(layout.trendDays, 7)
})

test('P 龄按年月或周日显示并拒绝无效日期', () => {
  const now = Date.parse('2026-12-29T00:00:00Z')
  assert.equal(accountAge('2024-12-29', false, now), '2 年')
  assert.equal(accountAge('2026-12-08', true, now), '3 周 0 天')
  assert.equal(accountAge('not-a-date', false, now), '未登记')
})

test('月度趋势将同月的时间戳归并，普通趋势保留日期', () => {
  const dashboard = new DashboardData({
    upload_month_increment_data_list: [{
      name: '站点', value: [
        { created_at: '2026-12-01T00:00:00Z', uploaded: 10, downloaded: 2, published: 1 },
        { created_at: '2026-12-29T00:00:00Z', uploaded: 5, downloaded: 3, published: 2 }
      ]
    }],
    stack_chart_data_list: [{
      name: '站点', value: [
        { created_at: '2026-12-01', uploaded: 10, downloaded: 2 },
        { created_at: '2026-12-02', uploaded: 5, downloaded: 3 }
      ]
    }]
  })
  assert.deepEqual(dashboard.trend(12, true).map(item => [item.date, item.uploaded, item.published]), [['2026-12', 15, 3]])
  assert.deepEqual(dashboard.trend(1).map(item => item.date), ['2026-12-02'])
})

test('大列表仅向画布提供前 N 项及其余汇总，合并上传和下载并遮挡名称', () => {
  const { VolumeTile } = model('Dashboard')
  const data = new DashboardData({status_list: Array.from({ length: 10000 }, (_, n) => ({
    name: '这是很长的站点名称' + n, value: { uploaded: 5, downloaded: 3 }
  }))})
  const tiles = VolumeTile.fromSites(data.statusList, 15, true)
  assert.equal(tiles.length, 16)
  assert.equal(tiles[0].name, '这*0')
  assert.equal(tiles.at(-1).remaining, 9985)
  assert.equal(tiles.at(-1).uploaded, 9985 * 5)
  assert.equal(tiles.at(-1).downloaded, 9985 * 3)
  assert.deepEqual(VolumeTile.fromSites([], 15, false), [])
})

test('发种单独缩放，极端差值可见且隐藏指标不影响刻度', () => {
  const { TrendScale } = model('Dashboard')
  const scale = new TrendScale([{uploaded: 2 ** 63, downloaded: 1, published: 20}], ['upload', 'download', 'published'])
  assert.equal(scale.height(1), 2)
  assert.equal(scale.height(10, true), 48)
  assert.equal(scale.height(2 ** 63), 96)
  assert.equal(scale.height(-3), 0)
  assert.equal(new TrendScale([], []).height(1), 0)
  assert.equal(new TrendScale([{uploaded: 1e30, downloaded: 1}], ['download']).height(1), 96)
})

test('月度明细与选中月份汇总一致，过滤空值和无效数值', () => {
  const data = new DashboardData({upload_month_increment_data_list: [
    { name: '甲', value: [{created_at:'2026-10-01', uploaded: 30},{created_at:'2026-10-02', downloaded: 5}] },
    { name: '乙', value: [{created_at:'2026-09', published: 3},{created_at:'2026-10', published: 1}] },
    { name: '丙', value: [{created_at:'2026-10', uploaded: 'Infinity'}] }
  ]})
  assert.deepEqual(data.details('2026-10', true).map(x => [x.name, x.uploaded, x.downloaded, x.published]),
    [['甲',30,5,0],['乙',0,0,1]])
  assert.deepEqual(data.details('2026-11', true), [])
})

test('下载中与发种数使用独立指标，并迁移旧版合并偏好', () => {
  assert.equal(OVERVIEW_METRICS.totalLeeching, '下载中')
  assert.equal(OVERVIEW_METRICS.totalPublished, '发种数')
  const defaults = new DashboardLayout()
  assert.equal(defaults.metricVisible('totalLeeching'), true)
  assert.equal(defaults.metricVisible('totalPublished'), true)
  const legacy = new DashboardLayout({ metrics: ['totalUploaded', 'activity'] })
  assert.equal(legacy.metricVisible('totalUploaded'), true)
  assert.equal(legacy.metricVisible('totalLeeching'), true)
  assert.equal(legacy.metricVisible('totalPublished'), true)
  assert.equal(legacy.metricVisible('totalDownloaded'), false)
  const page = require('node:fs').readFileSync(require('node:path').resolve(__dirname, '../entry/src/main/ets/pages/DashboardPage.ets'), 'utf8')
  assert.match(page, /Text\(`\$\{this\.num\('siteCount'\)\} 个站点`\)/)
  assert.doesNotMatch(page, /个站点 · 发布/)
  assert.match(page, /this\.statCard\('⬇️', '下载中'/)
  assert.match(page, /this\.statCard\('⬆️', '发种数'/)
  assert.doesNotMatch(page, /metricVisible\('activity'\)/)
})
