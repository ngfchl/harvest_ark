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
