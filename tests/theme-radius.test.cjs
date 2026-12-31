const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')

const root = path.resolve(__dirname, '../entry/src/main/ets')

function sources(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
    const full = path.join(dir, entry.name)
    return entry.isDirectory() ? sources(full) : full.endsWith('.ets') ? [full] : []
  })
}

test('Sheet 和按钮共用当前卡片圆角', () => {
  const theme = fs.readFileSync(path.join(root, 'common/AppTheme.ets'), 'utf8')
  assert.match(theme, /static get radiusSheet\(\): number \{\s*return AppTheme\.radiusCard;/)
  assert.match(theme, /static get radiusButton\(\): number \{\s*return AppTheme\.radiusCard;/)
  assert.match(theme, /return LengthMetrics\.vp\(AppTheme\.radiusSheet\);/)

  let sheetCount = 0
  for (const file of sources(root)) {
    const source = fs.readFileSync(file, 'utf8')
    let offset = 0
    while ((offset = source.indexOf('.bindSheet(', offset)) >= 0) {
      const options = source.slice(offset, offset + 350)
      assert.match(options, /radius:\s*AppTheme\.sheetRadius/, `${path.relative(root, file)} 的 Sheet 应使用主题圆角`)
      assert.match(options, /height:\s*SheetSize\.FIT_CONTENT/, file)
      assert.match(options, /showClose:\s*(true|false)/, file)
      if (!/this\.(accountMenu|siteMenuSheet|downloaderMenuSheet|detailSheetBuilder)\(\)/.test(options)) {
        assert.match(options, /showClose:\s*false/, file)
      }
      sheetCount++
      offset += 11
    }
  }
  assert.ok(sheetCount >= 23)
})

test('公共按钮和主题预览没有固定圆角回退', () => {
  const files = [
    'components/ActionButtons.ets',
    'components/PageControls.ets',
    'components/MenuToggle.ets',
    'components/ThemedWidgets.ets',
    'components/ThemeSheet.ets',
    'components/FormControls.ets',
    'components/GlassSurface.ets',
    'components/ShellNavItem.ets'
  ]
  for (const file of files) {
    const source = fs.readFileSync(path.join(root, file), 'utf8')
    assert.doesNotMatch(source, /ButtonType\.Capsule/, file)
  }
  const themeSheet = fs.readFileSync(path.join(root, 'components/ThemeSheet.ets'), 'utf8')
  assert.match(themeSheet, /@Prop radius: number = AppTheme\.radiusButton;/)
  assert.match(themeSheet, /\.borderRadius\(this\.radius\)/)
  assert.match(themeSheet, /this\.appearanceChanged\(this\.radius, this\.palette\(\)\.card\);/)
  const shell = fs.readFileSync(path.join(root, 'pages/ShellPage.ets'), 'utf8')
  assert.match(shell, /radius: AppTheme\.sheetRadiusFor\(this\.themeRadius\)/)
})
