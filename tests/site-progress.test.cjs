const test = require('node:test')
const assert = require('node:assert/strict')
const model = require('./ark-models.cjs')
const { SiteInfo } = model('Models')
const { SiteProgress, SiteLevel, levelMilestone, sizeBytes, SiteTrend } = model('SiteProgress')
const levels = [
  new SiteLevel('VIP',{level_id:0,graduation:true}),
  new SiteLevel('first',{level_id:1,name:'一级',keep_account:true}),
  new SiteLevel('second',{level_id:3,level:'二级',graduation:true,days:4,downloaded:'100GB',ratio:1.5}),
  new SiteLevel('third',{level_id:7,uploaded:'1.5 TiB',ratio:2}),
]
const gb = 1024**3
test('等级门槛与周数，推算上传量使用实际下载量和最低下载量中的较大值',()=>{
  const site=SiteInfo.fromJson({time_join:'2026-01-01',status:{'2026-01-14':{my_level:'一级',uploaded:28*gb,downloaded:56*gb,ratio:0.5}}})
  const p = new SiteProgress(levels,site,Date.parse('2026-01-14'))
  assert.equal(p.title,'下一等级 · 二级')
  assert.equal(p.milestone,'保号')
  assert.deepEqual(p.goals.map(g=>g.remaining),[122*gb,44*gb,15,1])
  site.latestDailyStatus.downloaded=120*gb
  assert.equal(new SiteProgress(levels,site).goals[0].required,180*gb)
  site.levelName='二级'
  assert.equal(new SiteProgress(levels,site).goals[0].required,1536*gb)
  assert.equal(sizeBytes('1,024 MiB'),gb)
  assert.equal(sizeBytes('x'),0)
})
test('里程碑按等级继承，VIP 和未知等级不推断下一等级',()=>{
  assert.equal(levelMilestone(levels,'first'),'保号')
  assert.equal(levelMilestone(levels,'third'),'毕业')
  assert.equal(levelMilestone(levels,'未知'),'')
  const site=SiteInfo.fromJson({status:{today:{my_level:'VIP'}}})
  assert.equal(new SiteProgress(levels,site).goals.length,0)
  assert.equal(levelMilestone(levels,'VIP'),'毕业')
})
test('按时间只取最近的记录，支持空值和零值',()=>{
  const site=SiteInfo.fromJson({status:{'2026-02-11':{uploaded:3},'2026-02-09':{uploaded:1},'2026-02-10':{uploaded:2}}})
  assert.deepEqual(new SiteTrend(site,0,2).values,[2,3])
  assert.equal(new SiteTrend(site,1,30).max,0)
  assert.deepEqual(new SiteTrend(new SiteInfo(),2,7).days,[])
})
