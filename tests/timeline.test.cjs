const test = require('node:test')
const assert = require('node:assert/strict')
const model = require('./ark-models.cjs')
const { SiteInfo } = model('Models')
const { TimelineRow, registrationTime } = model('SiteTimeline')
const account = (id, available, time, invites) => SiteInfo.fromJson({
  id, site: 'example', username: 'TEST' + id, available, time_join: time,
  status: { '2025-01-02': { invitation: invites } }
})
const rows = [
  new TimelineRow('example', 'B', [], account(2, true, '', 2)),
  new TimelineRow('example', 'C', [], account(3, false, '2020-01-01', 7)),
  new TimelineRow('free', 'D', ['javascript:alert(1)', 'https://example.org'], undefined),
  new TimelineRow('example', 'A', [], account(1, true, '2022-05-03', 0))
]
const names = (...args) => TimelineRow.filter(rows, ...args).map(r => r.title)
test('按启用、停用、未拥有分组，同站多账号和未知日期不丢失', () => {
  assert.deepEqual(names(0, 0, false, true, ''), ['A', 'B', 'C', 'D'])
  assert.deepEqual(names(0, 0, false, false, ''), ['A', 'B', 'C', 'D'])
  assert.deepEqual(names(1, 1, true, false, ''), ['B', 'C'])
  assert.deepEqual(names(2, 0, false, true, ''), ['D'])
  assert.deepEqual(names(1, 2, false, true, 'test1'), ['A'])
})
test('清理非法日期和链接', () => {
  assert.equal(registrationTime('0001-01-01'), 0)
  assert.equal(registrationTime('2100-01-01'), 0)
  assert.equal(registrationTime('not a date'), 0)
  assert.deepEqual(rows[2].urls, ['https://example.org'])
})
