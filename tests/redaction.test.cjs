const test = require('node:test')
const assert = require('node:assert/strict')
const { redactLog } = require('./ark-models.cjs')('Redaction')

test('隐藏 JSON 中的令牌、密码、密钥及带查询参数的地址', () => {
  const message = '{"accessToken":"access-123","refresh_token":"refresh-123","password":"secret with spaces","passkey":"pass-123","api_key":"key-123","url":"https://www.example.test/download?authkey=auth-123"}'
  const safe = redactLog(message)
  for (const value of ['access-123', 'refresh-123', 'secret with spaces', 'pass-123', 'key-123', 'auth-123']) {
    assert.ok(!safe.includes(value), value)
  }
  assert.ok(safe.includes('https://www.example.test/download'))
})
test('隐藏完整 Cookie、Authorization、邮箱和 URL 用户密码', () => {
  const source = 'Authorization: Bearer abc.def.ghi\nCookie: uid=123; pass=abc123\nowner=alice@example.test\nhttps://alice:pwd@example.test/path'
  const safe = redactLog(source)
  for (const value of ['abc.def.ghi', 'uid=123', 'abc123', 'alice@example.test', 'alice:pwd']) {
    assert.ok(!safe.includes(value), value)
  }
  assert.ok(safe.includes('https://[已隐藏]@example.test/path'))
  assert.equal(redactLog('获取列表成功 · 200'), '获取列表成功 · 200')
})

test('剪贴板写入不使用受限共享范围设置', () => {
  const fs = require('node:fs')
  const path = require('node:path')
  const source = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/common/Clipboard.ets'), 'utf8')
  assert.match(source, /setData\(data\)/)
  assert.doesNotMatch(source, /shareOption|setAppShareOptions/)
})
