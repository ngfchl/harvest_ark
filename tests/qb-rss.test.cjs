const test = require('node:test')
const assert = require('node:assert/strict')
const { QbSource, QbRule, QbRequest, qbArticles, qbMatches, qbPath, ruleName } = require('./ark-models.cjs')('QbRss')
const service = require('./ark-service.cjs')
const root = '/api/option/downloaders/rss'
const article = { id:'a1', title:'Series S01', description:'<b>简介</b> &amp; <img src="remote">', isRead:false }
const tree = {
  影视: { 高清: { url:'https://example.test/feed', articles:[article, { id:'a2', title:'SERIES S02', is_read:true }] },
    更新: { uid:'u1', is_loading:true } },
  影视二: { url:'https://example.test/2', hasError:true, articles:[article] }, 空: {}
}

test('内置 RSS 解析嵌套目录、加载和错误状态，文章筛选区分同名前缀及已读', () => {
  const rows = QbSource.tree(tree)
  assert.deepEqual(rows.map(x=>[x.path,x.folder,x.depth]), [
    ['影视',true,0], ['影视\\高清',false,1], ['影视\\更新',false,1], ['影视二',false,0], ['空',true,0]
  ])
  assert.equal(rows[2].loading,true)
  assert.equal(rows[3].error,true)
  assert.equal(qbArticles(rows,'','',false).length,3)
  assert.deepEqual(qbArticles(rows,'影视',' series ',true).map(x=>x.id),['a1'])
  assert.equal(qbArticles(rows,'影视\\高清','s02',false)[0].read,true)
  assert.equal(qbArticles(rows,'影视','s01',true)[0].description,'简介  &')
  assert.deepEqual(QbSource.tree({}),[])
})

test('Go RawMessage 的 UTF-8 字节数组和旧 JSON 字符串与原对象一致，拒绝损坏数据', () => {
  const text = JSON.stringify(tree.影视)
  const expected = QbSource.tree({影视:tree.影视})
  for (const raw of [Array.from(new TextEncoder().encode(text)), text]) {
    assert.deepEqual(QbSource.tree({影视:raw}),expected)
  }
  for (const raw of [[300],['not bytes'],[91],null,'[]',1]) assert.throws(()=>QbSource.tree({坏节点:raw}))
  assert.throws(()=>QbRule.list({坏规则:'invalid'}))
})

test('规则编辑和切换开关保留原有下载参数、历史与扩展，旧键不与修改冲突', () => {
  const raw = {enabled:true,must_contain:'旧',affected_feeds:['url'],ignore_days:5, smart_filter:true,
    previouslyMatchedEpisodes:['S01E01'], torrentParams:{category:'TV',stopped:false,save_path:'/data',tags:['A']},
    custom:3, addPaused:false}
  const [rule] = QbRule.list({规则:raw})
  rule.enabled = false
  rule.include = '新'
  rule.feeds.push('url2')
  const body = rule.payload()
  assert.equal(body.rule_name,'规则')
  assert.equal(body.rule.mustContain,'新')
  assert.ok(!('must_contain' in body.rule))
  assert.deepEqual(body.rule.affectedFeeds,['url','url2'])
  assert.deepEqual(raw.affected_feeds,['url'])
  for (const key of ['previouslyMatchedEpisodes','torrentParams','custom','addPaused']) assert.deepEqual(body.rule[key],raw[key])
  assert.equal(body.rule.enabled,false)
  assert.equal(raw.enabled,true)
  assert.equal(new QbRule('新规则').payload().rule.enabled,false)
  rule.days='-1'
  assert.throws(()=>rule.payload(),/天数/)
})

test('匹配预览兼容按源分组、旧标题数组和空结果，规则名按单一路径段编码', () => {
  assert.deepEqual(qbMatches({源甲:['剧集'],源乙:['电影']}),['源甲 · 剧集','源乙 · 电影'])
  assert.deepEqual(qbMatches([{title:'旧'},'标题']),['旧','标题'])
  assert.deepEqual(qbMatches({}),[])
  const req = new QbRequest('4','DELETE','rules',{},'A #?')
  assert.equal(req.path,root+'/rules/4/A%20%23%3F')
  for (const value of ['a/b','..','a\\b','', 'a\nb']) assert.throws(()=>ruleName(value))
})

test('订阅操作使用 qBittorrent 路径和准确的 HTTP 方法，阻止无效地址与移动到自身下级', () => {
  const source = (op, v) => QbRequest.source('8',op,'剧集 / 高清',v)
  assert.equal(qbPath('a\\b/c'),'a\\b\\c')
  assert.deepEqual(source('move','电影/高清').body,{item_path:'剧集\\高清',dest_path:'电影\\高清'})
  assert.equal(source('remove').method,'DELETE')
  assert.equal(source('folder').path,root+'/folders/8')
  assert.equal(source('feed','https://example.test').method,'POST')
  assert.equal(source('url','https://example.test?a=3').method,'PUT')
  assert.equal(source('refresh').path,root+'/item/refresh/8')
  assert.deepEqual(source('read','42').body,{path:'剧集\\高清',article_id:'42'})
  assert.throws(()=>source('read',''))
  for (const bad of ['ftp://test','https://','https://?x','https://site:bad/feed','https://bad host']) {
    assert.throws(()=>source('feed',bad), /地址/)
  }
  for (const bad of ['剧集/高清', '剧集/高清/子目录','a//b','a/..','']) assert.throws(()=>source('move',bad))
  assert.throws(()=>QbRequest.source('0','folder','test'))
})

test('内置 RSS 使用隔离传输读写，覆盖服务器确认、不重复提交、失败回退及再试', async () => {
  const calls = []
  let defer = Promise.withResolvers()
  const transport = {
    get: async (path, query) => {
      calls.push(['get', path,query])
      if (path.includes('/matching/')) return {源甲:['剧集']}
      if (path.includes('/rules/')) return {A:{enabled:true}}
      return tree
    },
    put: (path, body) => {calls.push(['put',path,body]); return defer.promise},
    post: async (path, body) => {calls.push(['post',path,body]);return {ok:true}},
    delete: async (path, body) => {calls.push(['delete',path,body]); return {ok:true}}
  }
  const api = new (service('QbRssService',transport))()
  assert.equal((await api.tree('1')).length,5)
  assert.deepEqual(calls[0], ['get',root+'/1',{with_data:'true'}])
  assert.deepEqual(await api.matches('1','名 #'),['源甲 · 剧集'])
  assert.equal(calls[1][1],root+'/rules/matching/1/'+encodeURIComponent('名 #'))
  const [rule] = await api.rules('1')
  const copy = new QbRule(rule.name,rule.original)
  copy.enabled = false
  const req = new QbRequest('1','PUT','rules',copy.payload())
  const task = api.save(req)
  await assert.rejects(api.save(req),/重复/)
  defer.resolve({ok:false})
  await assert.rejects(task,/未确认/)
  assert.equal(calls.filter(x=>x[0]==='put').length,1)
  assert.equal(rule.enabled,true)
  defer = Promise.withResolvers()
  const toggle = new QbRequest('1','PUT','processing',{enabled:false})
  defer.resolve({enabled:true})
  await assert.rejects(api.save(toggle),/未确认/)
  defer = Promise.withResolvers()
  defer.resolve({enabled:false})
  await api.save(toggle)
  await api.save(QbRequest.source('1','read','源','a1'))
  await api.save(QbRequest.source('1','remove','源'))
  assert.deepEqual(calls.at(-2),['post',root+'/item/read/1',{path:'源',article_id:'a1'}])
  assert.deepEqual(calls.at(-1),['delete',root+'/item/1',{path:'源'}])
})
