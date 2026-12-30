const test = require('node:test')
const assert = require('node:assert/strict')
const {
  normalizeThemeScheme, normalizeThemeColor, readThemeOverrides, writeThemeOverrides,
  resolveThemePalette, readableThemeText, readableThemeAccent, themeContrast
} = require('./ark-models.cjs')('ThemePalette')

const empty = () => readThemeOverrides(undefined)

test('主题方案与颜色值严格规范化', () => {
  assert.equal(normalizeThemeScheme('slate'), 'slate')
  assert.equal(normalizeThemeScheme('unknown'), 'neutral')
  assert.equal(normalizeThemeColor('#a1b2c3'), '#A1B2C3')
  assert.equal(normalizeThemeColor('red', '#123456'), '#123456')
})

test('旧配置没有颜色覆盖时使用完整默认配色', () => {
  const light = resolveThemePalette('#0369A1', false, 'neutral', empty())
  const dark = resolveThemePalette('#0369A1', true, 'neutral', empty())
  assert.equal(light.background, '#F8FAFC')
  assert.equal(light.foreground, '#0F172A')
  assert.equal(light.secondary, '#475569')
  assert.notEqual(light.background, dark.background)
  assert.ok(themeContrast(dark.foreground, dark.background) >= 7)
  assert.ok(themeContrast(dark.secondary, dark.background) >= 4.5)
})

test('基础色调提供独立的背景、前景和次要文字', () => {
  const zinc = resolveThemePalette('#0369A1', true, 'zinc', empty())
  const stone = resolveThemePalette('#0369A1', true, 'stone', empty())
  assert.equal(zinc.background, '#101012')
  assert.equal(stone.background, '#171513')
  assert.notEqual(zinc.foreground, stone.foreground)
  assert.ok(themeContrast(zinc.foreground, zinc.card) >= 7)
  assert.ok(themeContrast(stone.foreground, stone.card) >= 7)
})

test('自定义背景自动派生可读前景和表面，显式颜色保留', () => {
  const automatic = readThemeOverrides({ background: '#111827' })
  const palette = resolveThemePalette('#0369A1', true, 'neutral', automatic)
  assert.equal(palette.background, '#111827')
  assert.ok(themeContrast(palette.foreground, palette.background) >= 7)
  assert.ok(palette.card !== palette.background)
  assert.ok(palette.border !== palette.background)
  const custom = readThemeOverrides({ background: '#111827', foreground: '#E0F2FE', secondary: '#BFDBFE' })
  const explicit = resolveThemePalette('#0369A1', true, 'neutral', custom)
  assert.equal(explicit.foreground, '#E0F2FE')
  assert.equal(explicit.secondary, '#BFDBFE')
})

test('强调色和按钮文字满足可读性，颜色覆盖可往返序列化', () => {
  assert.equal(readableThemeText('#FACC15'), '#0F172A')
  assert.equal(readableThemeText('#0369A1'), '#FFFFFF')
  const darkAccent = readableThemeAccent('#0369A1', '#10243B')
  assert.ok(themeContrast(darkAccent, '#10243B') >= 4.5)
  const overrides = readThemeOverrides({ background: '#FFFFFF', foreground: '#18181B', secondary: '#52525B' })
  const restored = readThemeOverrides(writeThemeOverrides(overrides))
  assert.equal(restored.background, overrides.background)
  assert.equal(restored.foreground, overrides.foreground)
  assert.equal(restored.secondary, overrides.secondary)
})
