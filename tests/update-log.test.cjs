const test = require('node:test')
const assert = require('node:assert/strict')
const { UpdateLog } = require('./ark-models.cjs')('UpdateLog')

test('release timeline retains the installed version when outside the published history', () => {
  const data = {
    local_logs: { hex: 'dev', date: 'unknown', data: '' },
    update: true,
    update_notes: [
      { hex: 'dev0.7.2', data: '# 更新日志\n- **新功能**' },
      { hex: 'dev0.7.1', data: '旧版本' }
    ]
  }
  const log = UpdateLog.parse(data)
  assert.equal(log.current, 2)
  assert.equal(log.pending, 2)
  assert.equal(log.entries[2].hash, 'dev')
  assert.equal(log.entries[0].message, data.update_notes[0].data)
})

test('installed release matches equivalent tags and abbreviated commit IDs', () => {
  const release = UpdateLog.parse({
    local_logs: { hex: 'v0.7.1', data: '当前版本说明' }, update: true,
    update_notes: [{ hex: '0.7.2', data: '新版本' }, { hex: '0.7.1', data: '当前版本' }]
  })
  assert.equal(release.current, 1)
  assert.equal(release.pending, 1)
  assert.equal(release.entries.length, 2)
  const sites = UpdateLog.parse({
    local_logs: { hex: 'ad1fa352a4a6da02' }, update: true,
    update_notes: [{ hex: '72bc58417ee4f4e9', data: '新版本' }, { hex: 'ad1fa352', data: '当前版本' }]
  })
  assert.equal(sites.current, 1)
})

test('explicit no-update response preserves history without marking it as pending', () => {
  const log = UpdateLog.parse({
    local_logs: { hex: 'dev0.7.9', data: '当前' }, update: false,
    update_notes: [{ hex: 'dev0.7.8', data: '历史' }]
  })
  assert.equal(log.current, 1)
  assert.equal(log.pending, 0)
  assert.equal(log.needsUpdate, false)
  assert.equal(log.status(), '已是最新')
})
