const test = require('node:test')
const assert = require('node:assert/strict')
const { readThemeMode, resolveDark } = require('./ark-models.cjs')('ThemeMode')

test('新安装默认跟随系统，保留旧版手动深浅色偏好', () => {
  assert.equal(readThemeMode(undefined, undefined), 'system')
  assert.equal(readThemeMode(undefined, true), 'dark')
  assert.equal(readThemeMode(undefined, false), 'light')
  assert.equal(readThemeMode('system', false), 'system')
  assert.equal(readThemeMode('dark', false), 'dark')
  assert.equal(readThemeMode('light', true), 'light')
})

test('跟随系统响应深浅色切换，手动模式保持独立', () => {
  assert.equal(resolveDark('system', true), true)
  assert.equal(resolveDark('system', false), false)
  assert.equal(resolveDark('dark', false), true)
  assert.equal(resolveDark('light', true), false)
})
