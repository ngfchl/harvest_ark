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

test('独立 ArkUI 页面、启动页与路由注册一致', () => {
  const module = JSON.parse(read('entry/src/main/module.json5')).module
  const file = module.pages.replace('$profile:', '') + '.json'
  const routes = JSON.parse(read('entry/src/main/resources/base/profile/' + file)).src
  const directory = 'entry/src/main/ets/pages/'
  const entries = fs.readdirSync(path.join(root,directory))
    .filter(name => name.endsWith('.ets') && /^@Entry\b/m.test(read(directory + name)))
    .map(name => 'pages/' + name.slice(0,-4))
  assert.deepEqual(routes.slice().sort(), entries.sort())
  const ability = module.abilities.find(a => a.name === module.mainElement)
  const initial = read('entry/src/main/' + ability.srcEntry).match(/loadContent\('([^']+)'/)[1]
  assert.equal(routes[0], initial)
  for (const section of ['pages','components','state']) {
    const base = 'entry/src/main/ets/' + section + '/'
    for (const name of fs.readdirSync(path.join(root,base)).filter(n=>n.endsWith('.ets'))) {
      for (const [, direct, dynamic] of read(base + name).matchAll(/['"](pages\/\w+)['"]|this\.open\('([A-Za-z]+Page)'\)/g)) {
        const target = direct || 'pages/' + dynamic
        assert.ok(routes.includes(target),name + ' references missing route ' + target)
      }
    }
  }
})

test('设备和网络权限与当前交付范围一致，权限说明可解析', () => {
  const module = JSON.parse(read('entry/src/main/module.json5')).module
  assert.deepEqual(module.deviceTypes.slice().sort(), ['2in1','phone','tablet'])
  assert.deepEqual(module.requestPermissions.map(p => p.name), ['ohos.permission.INTERNET'])
  const strings = JSON.parse(read('entry/src/main/resources/base/element/string.json')).string
  for (const permission of module.requestPermissions) {
    assert.ok(strings.some(s=>'$string:' + s.name === permission.reason && s.value.trim()))
    assert.ok(permission.usedScene.abilities.every(name => module.abilities.some(a=>a.name === name)))
  }
})
