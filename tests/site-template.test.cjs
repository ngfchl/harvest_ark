const test = require('node:test')
const assert = require('node:assert/strict')
const { SiteTemplate, templateText } = require('./ark-models.cjs')('SiteTemplate')

test('模板支持多级表、数组、转义、中文等级、保留扩展字段与负等级', () => {
  const text=templateText({data:{config:{
    url:['https://example.com/'], name:'模板', page_search:['/search?q={}#fragment','a=b'],
    rules:{field:'a"b#c'}, level:{'新手.A':{level_id:-1},VIP:{level_id:0},other:{level_id:0}},
    buy_action:{'选项 1':'value'}
  }}})
  const template=new SiteTemplate(text)
  template.validate()
  assert.equal(template.levels,3)
  const out=template.withBasics('新名称',['https://example.net/'])
  assert.match(out,/\[level\."新手\.A"\]/)
  assert.match(out,/a\\"b#c/)
  assert.match(out,/"选项 1" = "value"/)
  assert.equal(new SiteTemplate(out).name,'新名称')
})

test('TOML 保留注释、单引号及尾随逗号，禁止重复键和错误格式', () => {
  const base="name='站点'\nurl = [ 'https://example.com/', ]\n# 说明\n"
  new SiteTemplate(base).validate()
  assert.match(new SiteTemplate(base).withBasics('测试',['http://example.com']),/# 说明/)
  assert.throws(()=>new SiteTemplate(base+'name="重复"'),/第 4 行/)
  assert.throws(()=>new SiteTemplate(base+'v="未闭合'),/引号/)
  assert.throws(()=>new SiteTemplate(base+'[level.x]\nlevel_id=1\n[level.y]\nlevel_id=1').validate(),/重复的等级/)
  assert.throws(()=>new SiteTemplate(base.replace('站点','../abc')).validate(),/配置名/)
  assert.throws(()=>new SiteTemplate(base.replace('https://','file://')).validate(),/地址/)
})
