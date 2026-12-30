const test = require('node:test')
const assert = require('node:assert/strict')
const { OPTION_DEFS, OptionItem } = require('./ark-models.cjs')('Options')
const option = (name, value) => new OptionItem(OPTION_DEFS.find(d => d.name === name), { id: 42, value })

test('默认开关与页面展示一致，保留已有 false 值', () => {
  assert.deepEqual(option('iyuu_push', {}).payload().value, { repeat: false })
  assert.equal(option('auto_import_tags', {}).checked('repeat'), false)
  const item = option('notice_content_item', '{"invite":false,"hr":1,"privateFlag":0}')
  const data = item.payload().value
  assert.equal(data.invite, false)
  assert.equal(data.hr, true)
  assert.equal(data.downloaded, true)
  assert.equal(data.privateFlag, 0)
})
test('QQ 接收 UID 编辑后延续原字段类型', () => {
  const item = option('qqbot_push', { uids: ['a', 'b'] })
  assert.equal(item.text('uids'), 'a, b')
  item.value.uids = ' x，y,\nz '
  assert.deepEqual(item.payload().value.uids, ['x', 'y', 'z'])
  assert.equal(option('qqbot_push', { uids: 'x,y' }).payload().value.uids, 'x,y')
})
test('兼容旧字段名和多行数组，不按逗号拆分发言', () => {
  const item = option('ssdforum', { today_say: ['a', 'b'] })
  assert.equal(item.text('todaysay'), 'a\nb')
  item.value[item.fieldKey('todaysay')] = 'a,b\nc'
  assert.deepEqual(item.payload().value.today_say, ['a,b', 'c'])
  assert.equal(option('wechat_work_push', { corp_secret: 'value' }).text('corpsecret'), 'value')
})
test('错误配置不可覆盖，校验数量并保留 0', () => {
  for (const bad of ['{broken', '[]', 1]) assert.throws(() => option('bark_push', bad).payload())
  assert.throws(() => option('aggregation_search', { limit: '-1' }).payload())
  assert.equal(option('aggregation_search', { limit: '0' }).payload().value.limit, 0)
})

test('账号权限要求启用、超级用户及授权管理员，普通超级用户无授权管理权', () => {
  const { canAccessAccount } = require('./ark-models.cjs')('Accounts')
  assert.equal(canAccessAccount(true, false, false, false), false)
  assert.equal(canAccessAccount(false, true, true, false), false)
  assert.equal(canAccessAccount(true, true, false, false), true)
  assert.equal(canAccessAccount(true, true, false, true), false)
  assert.equal(canAccessAccount(true, true, true, true), true)
})


test('授权管理入口固定为 ngfchl@126.com，且要求启用的超级用户', () => {
  const { ADMIN_USER_AUTHORIZED_EMAIL, canOpenAdminUsers, canShowAdminUsersEntry } = require('./ark-models.cjs')('Accounts')
  const { User } = require('./ark-models.cjs')('Models')
  const user = new User(); user.isActive = true; user.isSuperuser = true
  assert.equal(ADMIN_USER_AUTHORIZED_EMAIL, 'ngfchl@126.com')
  assert.equal(canOpenAdminUsers({username:'ngfchl@126.com'}), true)
  assert.equal(canOpenAdminUsers({username:' NGFCHL@126.COM '}), true)
  assert.equal(canOpenAdminUsers({username:'other@example.com'}), false)
  assert.equal(canShowAdminUsersEntry(true, user, {username:'ngfchl@126.com'}), true)
  user.isSuperuser = false
  assert.equal(canShowAdminUsersEntry(true, user, {username:'ngfchl@126.com'}), false)
  user.isSuperuser = true; user.isActive = false
  assert.equal(canShowAdminUsersEntry(true, user, {username:'ngfchl@126.com'}), false)
  user.isActive = true
  assert.equal(canShowAdminUsersEntry(true, user, {username:'other@example.com'}), false)
})

test('授权状态区分有效、试用、过期和获取失败', () => {
  const { AuthInfoStatus, licenseExpired, canShowAdminUsersEntry } = require('./ark-models.cjs')('Accounts')
  const { User } = require('./ark-models.cjs')('Models')
  const now = Date.parse('2026-12-30T12:00:00+08:00')
  assert.equal(licenseExpired('2026-12-29', now), true)
  assert.equal(licenseExpired('2026-12-30', now), false)
  assert.equal(licenseExpired('授权码已过期！', now), true)
  assert.equal(licenseExpired('未知', now), false)
  assert.equal(new AuthInfoStatus({ username: 'ngfchl@126.com', time_expire: '2123-06-05' }, '', now).state, 'valid')
  assert.equal(new AuthInfoStatus({ username: 'ngfchl@126.com', time_expire: '2123-06-05', try_user: true }, '', now).state, 'trial')
  const expired = new AuthInfoStatus({ username: 'ngfchl@126.com', time_expire: '授权码已过期！' }, '', now)
  assert.equal(expired.state, 'expired')
  assert.equal(expired.message, '授权已过期')
  const failed = new AuthInfoStatus(null, '服务不可用', now)
  assert.equal(failed.state, 'error')
  assert.match(failed.message, /获取失败.*服务不可用/)
  const user = new User()
  user.isActive = true
  user.isSuperuser = true
  assert.equal(canShowAdminUsersEntry(true, user, { username: 'ngfchl@126.com', time_expire: '2123-06-05' }), true)
  assert.equal(canShowAdminUsersEntry(true, user, { username: 'ngfchl@126.com', time_expire: '授权码已过期！' }), false)
})
