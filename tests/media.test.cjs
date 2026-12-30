const test = require('node:test')
const assert = require('node:assert/strict')
const model = require('./ark-models.cjs')
const { MediaSummary, MediaDetails, uniqueMedia } = model('Media')
const { MediaItem, DoubanItem } = model('Models')
const tmdb = raw => MediaSummary.tmdb(MediaItem.fromList([raw])[0])

test('搜索人物的代表作能在人物详情缺少作品时保留，同号电影和剧集分开', () => {
  const item = tmdb({ media_type: 'person', id: 1, name: '演员', profile_path: '/actor.jpg', known_for: [
    {id: 2, title: '电影'}, {id: 2, title: '译名'}, {id: 2, name: '剧', first_air_date: '2020'}, null
  ]})
  assert.equal(item.endpoint, '/api/tmdb/person/1')
  assert.match(item.poster, /actor.jpg$/)
  const details = MediaDetails.fromJson({ biography: '生平', birthday: '2000-01-02' }, item)
  assert.equal(details.summary, '生平')
  assert.deepEqual(details.knownFor.map(x => x.endpoint), ['/api/tmdb/movie/2', '/api/tmdb/tv/2'])
  assert.equal(uniqueMedia([item,item,tmdb({id:2})]).length,1)
})

test('豆瓣搜索对象、演职员和人物资料使用豆瓣 ID，保留无 ID 姓名供搜索', () => {
  const film = MediaSummary.douban(DoubanItem.fromSearch({target_type:'movie',target:{id:'77',title:'电影',rating:{value:8.5}}}))
  assert.equal(film.endpoint,'/api/option/douban/subject/77')
  assert.equal(film.rating,'8.5')
  const details = MediaDetails.fromJson({actors:[{name:'甲',uri:'douban://douban.com/celebrity/99'},{name:'乙'}],
    pic:{normal:'https://example.com/p.jpg'},intro:'简介'},film)
  assert.equal(details.poster,'https://example.com/p.jpg')
  assert.deepEqual(details.persons.map(x=>x.endpoint),['/api/option/douban/celebrity/99',''])
  const person = MediaDetails.fromJson({description:['生平'],occupation:['导演','演员'],birth_place:'地点',
    birth_date:'1990',pic:'portrait',cookie:'private'},details.persons[0])
  assert.deepEqual([person.summary,person.department,person.placeOfBirth,person.birthday],['生平','导演 / 演员','地点','1990'])
  assert.equal(JSON.stringify(person).includes('private'),false)
})

test('季和集使用剧集 ID 与季集序号，特别篇、三位集号、空值、重复和无海报', () => {
  const tv = tmdb({id:42, name:'片名',media_type:'tv'})
  const detail = MediaDetails.fromJson({seasons:[{id:99,season_number:2},{season_number:0},{},{season_number:2},null]}, tv)
  assert.deepEqual(detail.parts.map(x=>x.keyword),['片名 S00','片名 S02'])
  const season = detail.parts[1]
  assert.equal(season.endpoint,'/api/tmdb/season/42/2')
  const episodes = MediaDetails.fromJson({episodes:[{episode_number:101},{episode_number:'5'},{episode_number:5}]},season).parts
  assert.deepEqual(episodes.map(x=>x.keyword),['片名 S02E05','片名 S02E101'])
  assert.equal(episodes[0].endpoint,'/api/tmdb/episode/42/2/5')
  assert.equal(episodes[0].poster,'')
  assert.deepEqual(MediaDetails.fromJson({}, tv).parts,[])
})
