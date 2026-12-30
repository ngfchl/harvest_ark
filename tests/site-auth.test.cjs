const test = require('node:test')
const assert = require('node:assert/strict')
const { parseSiteAuthResponse, siteMatchesYaowan, matchingYaowanSites, siteAuthUpdatePayload } = require('./ark-models.cjs')('SiteAuth')

test('药丸响应递归解析 token 与 UID 别名', () => {
  const result = parseSiteAuthResponse('{"data":{"access_token":"abc","nested":{"user_id":42}}}')
  assert.equal(result.token, 'abc')
  assert.equal(result.uid, '42')
  assert.equal(parseSiteAuthResponse({ uid: 7 }).uid, '7')
  assert.equal(parseSiteAuthResponse({ data: { ok: true } }).found, false)
})

test('按药丸域名和镜像匹配站点，排除其他站点', () => {
  assert.equal(siteMatchesYaowan({ site: '药丸', mirror: 'https://www.invites.fun/' }), true)
  assert.equal(siteMatchesYaowan({ site: 'invites.fun' }), true)
  assert.equal(siteMatchesYaowan({ site: '药丸', url: ['https://sub.invites.fun/'] }), true)
  assert.equal(siteMatchesYaowan({ site: '其他', mirror: 'https://evil-invites.fun/' }), false)
  assert.deepEqual(matchingYaowanSites([{id:1,site:'药丸',mirror:'https://www.invites.fun/'},{id:2,site:'其他'}]).map(x => x.id), [1])
})

test('回填只更新 authkey 和非空 UID，保留其他字段并去除状态历史', () => {
  const row = {id:1,site:'药丸',authkey:'old',user_id:'9',cookie:'cookie',custom:{keep:true},status:{history:1},updated_at:'old'}
  const payload = siteAuthUpdatePayload(row, 'new-token', '')
  assert.equal(payload.authkey, 'new-token')
  assert.equal(payload.user_id, '9')
  assert.equal(payload.cookie, 'cookie')
  assert.deepEqual(payload.custom, {keep:true})
  assert.equal(payload.status, undefined)
  assert.equal(siteAuthUpdatePayload(row, 'new-token', '42').user_id, '42')
})
