const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { execFileSync } = require('node:child_process')

const root = path.resolve(__dirname, '..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

test('仓库不跟踪签名私钥、证书请求或签名密码', () => {
  const tracked = execFileSync('git', ['ls-files'], { cwd: root, encoding: 'utf8' }).split('\n')
  assert.deepEqual(tracked.filter(file => /\.(p12|p7b|cer|csr|keystore|jks)$/i.test(file)), [])
  const profile = read('build-profile.json5')
  const forbiddenFields = ['signing' + 'Configs', 'debug' + 'Key', 'key' + 'Password',
    'store' + 'Password', 'cert' + 'path', 'store' + 'File']
  assert.ok(forbiddenFields.every(field => !profile.includes(field)))
  const ignore = read('.gitignore')
  assert.match(ignore, /^\.sign\/$/m)
  assert.match(ignore, /^\*\.p12$/m)
  assert.match(ignore, /^\*\.cer$/m)
  assert.match(ignore, /^\*\.csr$/m)
})

test('测试脚本只从环境读取服务器地址和账号', () => {
  const search = read('tools/test-search.py')
  assert.doesNotMatch(search, /192\.168\./)
  assert.doesNotMatch(search, /'password':\s*'/)
  assert.match(search, /HARVEST_BASE_URL/)
  assert.match(search, /HARVEST_USERNAME/)
  assert.match(search, /HARVEST_PASSWORD/)
})
