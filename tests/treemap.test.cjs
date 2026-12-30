const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { VolumeTile } = require('./ark-models.cjs')('Dashboard')

const root = path.resolve(__dirname, '../entry/src/main/ets')

test('站点体积分布保留站点、更多和收起色块类型', () => {
  assert.equal(new VolumeTile('站点', 10, 2).action, 'site')
  assert.equal(new VolumeTile('更多', 10, 0, 94, 'more').remaining, 94)
  assert.equal(new VolumeTile('收起', 10, 0, 0, 'reduce').action, 'reduce')
})

test('树图使用可读文字、点击 Tooltip 和分批展开全部站点', () => {
  const chart = fs.readFileSync(path.join(root, 'components/TreemapChart.ets'), 'utf8')
  const page = fs.readFileSync(path.join(root, 'pages/DashboardPage.ets'), 'utf8')
  assert.match(chart, /\.fontSize\(14\)/)
  assert.match(chart, /Text\('↑ ' \+ formatCompactBytes\(item\.uploaded\)\)/)
  assert.match(chart, /tooltipChanged: \(visible: boolean, name: string/)
  assert.match(chart, /this\.displayCount \+ 15/)
  assert.match(chart, /this\.displayCount - 15/)
  assert.match(chart, /Math\.abs\(width - this\.layoutWidth\)/)
  assert.match(page, /items: this\.siteStatuses\.map\(site => new VolumeTile/)
  assert.match(page, /displayLimit: this\.layout\.count/)
  assert.doesNotMatch(page, /VolumeTile\.fromSites\(this\.siteStatuses/)
  assert.match(page, /private treemapTooltip\(\)/)
  assert.match(page, /if \(this\.treemapTooltipVisible\) \{\s*this\.treemapTooltip\(\)/)
})
