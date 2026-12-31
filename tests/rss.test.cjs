const test = require('node:test')
const assert = require('node:assert/strict')
const { RssEntry, RssKind, RssRunResult, RssRunSummary, rssValues } = require('./ark-models.cjs')('Rss')

test('RSS 方案兼容别名、JSON 与文本数组，未识别字段无损保留', () => {
  const item = RssEntry.parse({
    id: '7', name: '高清', available: '1', start: '0', minSizeMb: '512', maxSizeMb: '2048',
    rssFeedIds: '[1,2,"3",0]', downloaderId: '4', downloaderCategory: 'tv',
    resolution: '1080p，2160p', video_codec: '["H264","H265"]', videoCodec: 'H265',
    custom_filter: { level: 2 }, server_version: 'old'
  })
  assert.deepEqual(item.feedIds, [1, 2, 3])
  assert.equal(item.start, false)
  assert.equal(item.minSize, '512')
  assert.equal(item.filters.video_codec, 'H264, H265')
  const payload = item.payload(RssKind.Plan)
  assert.deepEqual(payload.rss_feed_ids, [1, 2, 3])
  assert.deepEqual(payload.video_codec, ['H264', 'H265'])
  assert.deepEqual(payload.custom_filter, { level: 2 })
  assert.equal(payload.server_version, 'old')
})

test('旧方案大小和布尔值兼容，复制编辑不改变原对象', () => {
  const source = RssEntry.parse({ name: '旧方案', min_size: 2, max_size: 20, enabled: 'true', rss_list: '4,5' })
  assert.equal(source.minSize, '2048')
  assert.equal(source.maxSize, '20480')
  const copy = source.copy(RssKind.Plan)
  copy.name = '新方案'
  assert.equal(source.name, '旧方案')
  assert.deepEqual(copy.feedIds, [4, 5])
  assert.deepEqual(rssValues('[invalid'), [])
})

test('RSS 执行结果统计失败、跳过、推送和未变化，旧空响应可用', () => {
  const results = RssRunResult.list([
    { subscription_id: 1, name: '成功', pushed: true, message: '已推送' },
    { subscriptionId: 2, name: '失败', error: '订阅方案未配置下载器' },
    { subscription_id: 3, name: '跳过', pushed: true, message: '种子已推送过，跳过重复推送' },
    { subscription_id: 4, name: '无匹配', message: '没有获取到匹配的订阅数据' }
  ])
  const summary = new RssRunSummary(results)
  assert.deepEqual([summary.total, summary.pushed, summary.failed, summary.skipped, summary.pending], [4, 1, 1, 1, 1])
  assert.equal(results[1].failed, true)
  assert.deepEqual(RssRunResult.list(null), [])
})

test('历史和运行结果区分失败、跳过和普通未推送', () => {
  const failed = RssEntry.parse({ id: 3, title: '资源', success: false, error: '下载器断线' })
  assert.equal(failed.failed, true)
  assert.equal(RssEntry.parse({ pushed: 1 }).pushed, true)
  assert.equal(RssEntry.parse({ message: '种子已推送过，跳过重复推送' }).skipped, true)
})

test('八个方案过滤字段支持纯驼峰旧数据，编辑不留下矛盾的旧键', () => {
  const { PLAN_FILTERS } = require('./ark-models.cjs')('Rss')
  const old = {
    name: '夜间', startDownload: false, category:'剧集', rssList:['3',4], downloaderId:2,
    minSize:1, maxSize:4, downloaderSavePath:'/data', downloaderCategory:'old',
    resolution:'1080p', videoCodec:'H265', audioCodec:'["AAC","FLAC"]', source:['BluRay'],
    publisher:['team,one'], discount:'Free', tags:'原盘，字幕', exclude:'抢先版', extra_field:{ x:1 }
  }
  const draft = RssEntry.parse(old).copy(RssKind.Plan)
  assert.equal(draft.validate(RssKind.Plan),'')
  assert.equal(draft.start,false)
  assert.equal(draft.filters.video_codec,'H265')
  draft.filters.video_codec = 'AV1'
  const body = draft.payload(RssKind.Plan)
  assert.equal(body.start_download,false)
  assert.equal(body.min_size_mb,1024)
  assert.equal(body.max_size_mb,4096)
  assert.deepEqual(body.rss_feed_ids,[3,4])
  assert.equal(body.downloader_save_path,'/data')
  assert.equal(body.downloader_category,'old')
  assert.deepEqual(body.extra_field,{x:1})
  assert.deepEqual(PLAN_FILTERS.map(k=>body[k]), [
    ['1080p'],['AV1'],['AAC','FLAC'],['BluRay'],['team,one'],['Free'],['原盘','字幕'],['抢先版']
  ])
  assert.deepEqual(Object.keys(body).filter(k=>/[A-Z]/.test(k)),[])
  assert.equal(old.videoCodec,'H265')
  assert.equal(RssEntry.parse({name:'未配置'}).validate(RssKind.Plan),'请先选择下载器')
})

test('旧服务端历史包装、时间与关联名称兼容，推送、跳过、失败互斥', () => {
  const items = [
    {subscriptionName:'甲',feedName:'源',createdAt:'2026-12-12',magnet:'magnet:?xt=abc',isPushed:true},
    {pushed:1,message:'已推送过，跳过重复推送'},
    {success:'false',pushed:true,message:'附件',error:'连接失败'},
    {status:'skipped'}, {pushed:0}, {message:'订阅方案已禁用'},
    {title:'错误的名字',message:'错误的名字：已推送到下载器 3',pushed:true}
  ]
  const rows = RssEntry.list({data:{records:items}})
  assert.deepEqual(rows.map(i=>i.statusLabel),['已推送','已跳过','失败','已跳过','未推送','已跳过','已推送'])
  assert.equal(rows[2].message,'连接失败')
  assert.deepEqual([rows[0].subscriptionName,rows[0].feedName,rows[0].time,rows[0].torrentUrl],
    ['甲','源','2026-12-12','magnet:?xt=abc'])
  assert.equal(RssEntry.list({items:[]}).length,0)
  assert.equal(RssEntry.list({data:null}).length,0)
  assert.throws(()=>RssEntry.list({malformed:'x'}), /格式/)
  const result = RssRunResult.list({data:{results:items}})
  const summary = new RssRunSummary(result)
  assert.deepEqual([summary.total,summary.pushed,summary.skipped,summary.failed,summary.pending],[7,2,3,1,1])
  assert.deepEqual(RssRunResult.list({}),[])
})

test('旧版订阅预览仅在端点缺少时回退，执行错误和未确认的历史推送不会当成成功', async () => {
  class ServerError extends Error {
    constructor(statusCode) {super('HTTP '+statusCode); this.statusCode = statusCode}
  }
  let status = 405
  let gets = 0
  let reply = {pushed:false, message:'未配置下载器'}
  const RssService = require('./ark-service.cjs')('RssService',{
    post:async (path) => {
      if (path.endsWith('/preview')) throw new ServerError(status)
      return {items:[{message:'订阅方案未配置下载器'},{message:'没有获取到匹配的订阅数据'}]}
    },
    get:async (path, query) => {
      gets++
      assert.equal(path,'/api/option/rss/subscriptions/6/preview')
      assert.deepEqual(query,{limit:'20'})
      return {list:[{title:'样例'}]}
    },
    put:async path=>{assert.equal(path,'/api/option/rss/history/4/push');return reply}
  }, ServerError)
  assert.equal((await RssService.preview(RssKind.Subscription,6))[0].title,'样例')
  status = 500
  await assert.rejects(RssService.preview(RssKind.Subscription,6),/500/)
  assert.equal(gets,1)
  assert.deepEqual((await RssService.run()).map(i=>i.statusLabel),['失败','未推送'])
  assert.equal((await RssService.pushHistory(4)).failed,true)
  reply = {}
  assert.equal((await RssService.pushHistory(4)).failed,true)
  reply = {pushed:true,message:'推送成功'}
  assert.equal((await RssService.pushHistory(4)).statusLabel,'已推送')
  await assert.rejects(RssService.pushHistory(0),/编号/)
})

test('普通 RSS 保存失败保留编辑草稿，重试只使用更新后的标准字段', async () => {
  const initial = RssEntry.parse({id:1,name:'初始',planId:3,tmdbId:'11',imdbId:'tt1',doubanId:'12',future_flag:true})
  const copy = initial.copy(RssKind.Subscription)
  copy.name='新名字'
  let calls=0
  const service = require('./ark-service.cjs')('RssService',{put:async (path,body) => {
    calls++
    assert.equal(path, '/api/option/rss/subscriptions/1')
    assert.equal(body.name,'新名字')
    assert.equal(body.plan_id,3)
    assert.equal(body.tmdb_id,'11')
    assert.equal(body.douban_id,'12')
    assert.equal(body.imdb_id,'tt1')
    assert.equal(body.future_flag,true)
    assert.equal('planId' in body,false)
    if (calls===1) throw new Error('offline')
    return body
  }})
  await assert.rejects(service.save(RssKind.Subscription,copy),/offline/)
  assert.equal(initial.name,'初始')
  assert.equal(copy.name,'新名字')
  await service.save(RssKind.Subscription,copy)
  assert.equal(calls,2)
})
