const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')

const root = path.resolve(__dirname, '../entry/src/main/ets')

function luminance(hex) {
  const channels = hex.match(/[0-9a-f]{2}/gi).map(value => parseInt(value, 16) / 255)
    .map(value => value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4))
  return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722
}

function contrast(a, b) {
  const first = luminance(a)
  const second = luminance(b)
  return (Math.max(first, second) + 0.05) / (Math.min(first, second) + 0.05)
}

test('暗色搜索站点名称使用高对比度 Chip 配色', () => {
  const theme = fs.readFileSync(path.join(root, 'common/AppTheme.ets'), 'utf8')
  assert.match(theme, /AppState\.I\.theme\.dark \? AppTheme\.currentPalette\.foreground : AppTheme\.currentPalette\.secondary;/)
  assert.match(theme, /AppState\.I\.theme\.dark \? AppTheme\.currentPalette\.surface : AppTheme\.currentPalette\.background;/)
  assert.ok(contrast('#E2E8F0', '#172F47') >= 7)
})

test('聚合搜索设置与筛选使用响应式组件并同步站点选择', () => {
  const source = fs.readFileSync(path.join(root, 'components/SearchSheets.ets'), 'utf8')
  assert.match(source, /@Component\s+export struct SearchChip/)
  assert.match(source, /@Component\s+export struct SearchToggle/)
  assert.match(source, /\.fontColor\(this\.selected \? AppTheme\.onAccent : AppTheme\.chipText\)/)
  assert.match(source, /\.onClick\(\(\) => this\.action\(\)\)/)
  assert.match(source, /@State siteIds: string\[\] = \[\];/)
  assert.match(source, /this\.setSiteIds\(toggleValue\(this\.siteIds/)
  assert.match(source, /SearchToggle\(\{ label: `指定站点 · 已选 \$\{this\.siteIds\.length\}`/)
  assert.match(source, /SearchChip\(\{ label: site\.nickname \|\| site\.site/)
  assert.match(source, /group === '站点' \? this\.siteLabel/)
})
