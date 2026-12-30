const test = require('node:test')
const assert = require('node:assert/strict')
const model = require('./ark-models.cjs')
const { SiteInfo } = model('Models')
const { SiteFilter } = model('SiteFilter')
const { moveSite, bySiteOrder, siteRanks, mismatchedRanks, siteOrderChanged, canRunSiteAction, runSiteBatch } = model('SiteBatch')
const site = (id, rank = id) => SiteInfo.fromJson({ id, sort_id: rank, available: true, mail: id === 3 ? 8 : 0 })
const ids = rows => rows.map(s => s.id)
test('移动只交换必要的序号，失败后按读回值补交，自定义顺序优先于通知数', () => {
  const original = [site(1,10), site(2,50), site(3,90)]
  const target = moveSite(original, 1, 0)
  assert.deepEqual(ids(original), [1,2,3])
  for (const bad of [-1, 3, 0.5, NaN]) assert.deepEqual(moveSite(target, bad, 1), target)
  const ranks = siteRanks(target)
  assert.deepEqual(mismatchedRanks(ranks,original).map(s=>[s.site.id,s.rank]), [[2,10],[1,50]])
  original[0].sortId=50
  assert.deepEqual(mismatchedRanks(ranks,original).map(s=>s.site.id), [2])
  original[1].sortId=10
  const filter = SiteFilter.restore({sort:18})
  assert.deepEqual(ids(filter.apply(original, new Map(), '')), [2,1,3])
  assert.equal(mismatchedRanks(ranks,original).length,0)
})
test('重复序号按 ID 稳定排序，快照检测增删、重复和服务端改序',()=>{
  const old=[site(4,0),site(2,0),site(3,0)]
  assert.deepEqual(ids(bySiteOrder(old)),[2,3,4])
  assert.deepEqual(siteRanks(old).map(s=>s.rank),[1,2,3])
  assert.equal(siteOrderChanged(old, old.slice().reverse()),false)
  for (const current of [old.slice(0,2),old.concat(site(5)),[site(4,0),site(2,0),site(2,0)],[site(4,0),site(2,1),site(3,0)]]) {
    assert.ok(siteOrderChanged(old,current))
  }
})
test('批量签到排除已签到、未开启和停用的站点，操作只使用当前可选结果',()=>{
  const s=site(1)
  s.isSign=false
  assert.equal(canRunSiteAction(s,1),false)
  s.isSign=true
  assert.equal(canRunSiteAction(s,1),true)
  s.signInfo={[s.todayKey]:{}}
  assert.equal(canRunSiteAction(s,1),false)
  assert.deepEqual([0,2,3].map(i=>canRunSiteAction(s,i)),[true,false,true])
  s.available=false
  assert.deepEqual([0,1,2,3].map(i=>canRunSiteAction(s,i)),[false,false,true,false])
  assert.ok(!canRunSiteAction(site(0),0))
})
test('遇到失败继续，停止后只保留失败和未执行项',async()=>{
  const chosen=[site(2),site(1),site(3),site(4)]
  const seen=[],progress=[]
  const report=await runSiteBatch(chosen,async s=>{
    seen.push(s.id)
    if(s.id===1)throw Error('409')
  },()=>seen.length<3,n=>progress.push(n))
  assert.deepEqual(seen,[2,1,3])
  assert.deepEqual(progress,[1,2,3])
  assert.equal(report.summary,'已提交 2 · 失败 1 · 未执行 1')
  assert.deepEqual(report.errors,['409'])
  assert.deepEqual(report.remaining(chosen),[1,4])
})
