const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const root = path.resolve(__dirname, '../entry/src/main/ets')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

const lists = [
  'pages/SitesPage.ets', 'pages/DownloadsPage.ets', 'pages/TasksPage.ets',
  'pages/TorrentsPage.ets', 'pages/RssPage.ets', 'pages/NoticePage.ets',
  'pages/LogPage.ets', 'pages/AccountsPage.ets', 'pages/SiteTimelinePage.ets',
  'pages/SearchPage.ets', 'pages/LoginPage.ets', 'pages/NewsPage.ets',
  'pages/OptionPage.ets', 'pages/DashboardPage.ets', 'pages/AiPage.ets'
]

test('业务列表统一接入刷新和左右滑动操作', () => {
  for (const file of lists) {
    const source = read(file)
    assert.match(source, /ListRefresh|Refresh\(\{ refreshing/, file + ' 缺少下拉刷新')
    assert.match(source, /\.swipeAction\(/, file + ' 缺少条目滑动操作')
    assert.match(source, /SwipeEdgeEffect\.Spring/, file + ' 缺少统一边缘效果')
  }
})

test('统一组件负责刷新状态、滑动动作及收起逻辑', () => {
  const source = read('components/ListInteractions.ets')
  assert.match(source, /Refresh\(\{ refreshing: \$\$this\.running \}\)/)
  assert.match(source, /if \(this\.running\) return/)
  assert.match(source, /finally \{\s*this\.running = false/)
  assert.match(source, /scroller\.closeAllSwipeActions\(\)/)
  assert.match(source, /\.width\(76\)/)
  assert.match(source, /danger \? AppTheme\.danger : AppTheme\.accentLight/)
})

test('内置 RSS 保持当前实现，未被统一列表改动覆盖', () => {
  assert.match(read('pages/QbRssPage.ets'), /struct QbRssPage/)
})
