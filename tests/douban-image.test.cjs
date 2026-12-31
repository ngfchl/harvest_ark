const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const load = require('./ark-models.cjs')
const { DoubanItem } = load('Models')
const { MediaSummary, MediaDetails } = load('Media')

test('豆瓣列表、搜索和详情保留图片 Cookie', () => {
  const items = [
    DoubanItem.fromTop({ title: 'Top', poster: 'https://img.example/top.jpg', cookie: 'top=1' }),
    DoubanItem.fromHot({ title: 'Hot', cover: 'https://img.example/hot.jpg', cookie: 'hot=2' }),
    DoubanItem.fromNowPlaying({ title: 'Now', cover: { url: 'https://img.example/now.jpg' }, cookie: 'now=3' }),
    DoubanItem.fromRank({ title: 'Rank', cover_url: 'https://img.example/rank.jpg', cookie: 'rank=4' })
  ]
  assert.deepEqual(items.map(item => item.cookie), ['top=1', 'hot=2', 'now=3', 'rank=4'])
  const searched = DoubanItem.fromSearch({ target: { title: 'Search', cover_url: 'https://img.example/search.jpg', cookie: 'search=5' } })
  assert.equal(searched.cookie, 'search=5')
  const media = MediaSummary.douban(searched)
  assert.equal(media.cookie, 'search=5')
  assert.equal(JSON.stringify(MediaDetails.fromJson({ cookie: 'detail=6' }, media)).includes('detail=6'), false)
})

test('豆瓣图片请求使用独立 Cookie、Referer 和 User-Agent', () => {
  const source = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/common/DoubanImageLoader.ets'), 'utf8')
  assert.match(source, /'Referer': 'https:\/\/movie\.douban\.com\/'/)
  assert.match(source, /'User-Agent': DoubanImageLoader\.USER_AGENT/)
  assert.match(source, /headers\['Cookie'\] = cookie\.trim\(\)/)
  assert.doesNotMatch(source, /Authorization|accessToken|Http\.get/)
  assert.match(source, /image\.createImageSource\(body\)/)
})
