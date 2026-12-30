const test = require('node:test')
const assert = require('node:assert/strict')
const { ImportKind: K, validateImport, ImportResult, IMPORT_PATHS } = require('./ark-models.cjs')('Transfer')
const check = (kind, name, bytes, size = 400) => validateImport(kind, name, size, Buffer.from(bytes))
const zip = [80, 75, 3, 4]
test('PTPP 和 PT-depiler 区分格式，兼容 UTF-8 BOM、压缩和文本 PTD', () => {
  check(K.Ptpp, 'backup.zip', zip)
  check(K.Ptd, 'a.PTD', zip)
  check(K.Ptd, 'a.ptd', '\ufeff\n  {"x":1}')
  check(K.Ptd, 'a.json', '[]')
  assert.throws(() => check(K.Ptpp, 'a.zip', '{}'))
  assert.throws(() => check(K.Ptd, 'a.json', zip))
  assert.throws(() => check(K.Ptd, 'a.ptd', '<html>'))
  assert.equal(IMPORT_PATHS[K.Ptd], '/api/mysite/cookie/ptd')
})
test('数据库和备份校验原始文件头及大小', () => {
  check(K.Sqlite, 'a.sqlite3', 'SQLite format 3\0')
  check(K.Backup, 'b.zip', zip)
  assert.throws(() => check(K.Backup, 'b.zip', '{"code":1}'))
  assert.throws(() => check(K.Sqlite, 'a.sqlite3', zip))
  assert.throws(() => check(K.Backup, 'b.zip', zip, 257 * 1024 * 1024))
})
test('TOML 拒绝危险文件名、二进制及空文件，显示逐个结果', () => {
  check(K.Toml, '我的站点.toml', 'name = "test"')
  for (const name of ['../test.toml', 'foo\nx.toml', 'a.exe', 'a".toml']) {
    assert.throws(() => check(K.Toml, name, 'name = "x"'))
  }
  assert.throws(() => check(K.Toml, 'empty.toml', '', 0))
  assert.throws(() => check(K.Toml, 'a.toml', [0, 1, 2]))
  const result = new ImportResult(K.Toml, '完成', [{ name: 'a', succeed: true }, { name: 'b', succeed: false, msg: '同名' }])
  assert.equal(result.successes, 1)
  assert.deepEqual(result.failed, ['b · 同名'])
})
test('异步导入只显示任务信息', () => {
  const result = new ImportResult(K.Ptpp, '已发送', { task: { task_id: 'abc' } })
  assert.equal(result.successes, 0)
  assert.equal(result.taskId, 'abc')
  assert.equal(result.message, '已发送')
})
