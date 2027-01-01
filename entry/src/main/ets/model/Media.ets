import { API } from '../common/Api';
import { ImageProxy } from '../common/ImageProxy';
import { DoubanItem, MediaItem, ModelsSafe, parseNumeric } from './Models';

type JsonMap = Record<string, Object>;

function mapOf(value?: Object): JsonMap {
  return value && typeof value === 'object' && !Array.isArray(value) ? value as JsonMap : {};
}

function rows(value?: Object): JsonMap[] {
  return Array.isArray(value) ? (value as JsonMap[]).filter(v => !!v && typeof v === 'object' && !Array.isArray(v)) : [];
}

function text(row: JsonMap, keys: string[]): string {
  for (const key of keys) {
    const v = row[key];
    if ((typeof v === 'string' || typeof v === 'number') && String(v).trim()) return String(v).trim();
  }
  return '';
}

function names(values?: Object): string {
  if (typeof values === 'string') return values;
  if (!Array.isArray(values)) return '';
  return Array.from(new Set<string>((values as Object[]).map(item => typeof item === 'string' ? item :
    text(mapOf(item), ['name', 'english_name', 'title'])).filter(name => !!name))).join(' / ');
}

function doubanPoster(row: JsonMap): string {
  const pic = mapOf(row['pic'] || row['avatar'] || row['cover']);
  return ImageProxy.doubanImageUrl(text(row, ['cover_url', 'pic', 'avatar', 'poster']) ||
    text(pic, ['large', 'normal', 'url', 'medium']));
}

export function uniqueMedia(items: MediaSummary[]): MediaSummary[] {
  const seen = new Set<string>();
  return items.filter(item => {
    const key = item.key;
    if (!item.title || seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

export class MediaSummary {
  cookie: string = '';
  id: string = '';
  source: string = '';
  kind: string = '';
  title: string = '';
  poster: string = '';
  date: string = '';
  rating: string = '';
  overview: string = '';
  department: string = '';
  knownFor: MediaSummary[] = [];
  seriesTitle: string = '';
  season: number = -1;
  episode: number = -1;
  imdbId: string = '';

  static tmdb(item: MediaItem, kind: string = ''): MediaSummary {
    const media = new MediaSummary();
    media.id = item.id > 0 ? String(item.id) : '';
    media.source = 'TMDB';
    media.kind = kind || item.mediaType;
    media.title = item.title;
    media.poster = ImageProxy.tmdbImageUrl(item.poster);
    media.date = item.date;
    media.rating = item.rating > 0 ? item.rating.toFixed(1) : '';
    media.overview = item.overview;
    media.imdbId = item.imdbId;
    media.department = item.department;
    if (media.kind === 'person') {
      media.knownFor = uniqueMedia(item.knownFor.filter(work => work.mediaType !== 'person')
        .map(work => MediaSummary.tmdb(work)));
    }
    return media;
  }

  static douban(item: DoubanItem): MediaSummary {
    const media = new MediaSummary();
    media.id = item.id;
    media.source = '豆瓣';
    media.kind = item.kind;
    media.title = item.title;
    media.poster = ImageProxy.doubanImageUrl(item.poster);
    media.cookie = item.cookie;
    media.date = item.year;
    media.rating = Number(item.rating) > 0 ? item.rating : '';
    media.overview = item.subtitle;
    media.imdbId = item.imdbId;
    return media;
  }

  get key(): string {
    return `${this.source}:${this.kind}:${this.id || this.title + this.date}:${this.season}:${this.episode}`;
  }

  get label(): string {
    const labels: Record<string, string> = { 'tv': '剧集', 'movie': '电影', 'person': '人物', 'season': '季', 'episode': '集' };
    return labels[this.kind] ? this.source + ' · ' + labels[this.kind] : this.source;
  }

  get keyword(): string {
    if (this.season < 0) return this.title;
    const ep = this.episode >= 0 ? 'E' + String(this.episode).padStart(2, '0') : '';
    return `${this.seriesTitle} S${String(this.season).padStart(2, '0')}${ep}`;
  }

  get resourceKeyword(): string {
    const match = /tt\d+/i.exec(this.imdbId);
    const imdb = match ? match[0] : this.imdbId.trim();
    return imdb && !this.keyword.toLowerCase().includes(imdb.toLowerCase()) ? this.keyword + '||' + imdb : this.keyword;
  }

  get endpoint(): string {
    if (!this.id) return '';
    const id = encodeURIComponent(this.id);
    if (this.source === '豆瓣') return (this.kind === 'person' ? API.DOUBAN_CELEBRITY : API.DOUBAN_SUBJECT) + '/' + id;
    if (this.kind === 'season') return `${API.TMDB_SEASON}/${id}/${this.season}`;
    if (this.kind === 'episode') return `${API.TMDB_EPISODE}/${id}/${this.season}/${this.episode}`;
    const path = this.kind === 'person' ? API.TMDB_PERSON : this.kind === 'tv' ? API.TMDB_TV : API.TMDB_MOVIE;
    return `${path}/${id}`;
  }
}

function seriesParts(raw: Object | undefined, parent: MediaSummary, episodes: boolean): MediaSummary[] {
  const result: MediaSummary[] = [];
  if (parent.source !== 'TMDB' || parent.kind !== (episodes ? 'season' : 'tv')) return result;
  for (const row of rows(raw)) {
    const value = text(row, [episodes ? 'episode_number' : 'season_number']);
    if (!/^\d+$/.test(value) || !Number.isSafeInteger(Number(value))) continue;
    const part = MediaSummary.tmdb(MediaItem.fromList([row])[0], episodes ? 'episode' : 'season');
    part.id = parent.id;
    part.seriesTitle = parent.seriesTitle || parent.title;
    part.poster = part.poster || parent.poster;
    part.season = episodes ? parent.season : Number(value);
    part.episode = episodes ? Number(value) : -1;
    const index = episodes ? `第 ${part.episode} 集` : part.season === 0 ? '特别篇' : `第 ${part.season} 季`;
    part.title = !part.title || part.title === index ? index : index + ' · ' + part.title;
    const count = ModelsSafe.number(row, ['episode_count']);
    if (!episodes && count > 0) part.date = [part.date, `${count} 集`].filter(v => !!v).join(' · ');
    result.push(part);
  }
  return uniqueMedia(result).sort((a, b) => a.season - b.season || a.episode - b.episode);
}

function people(row: JsonMap, source: string): MediaSummary[] {
  const credits = mapOf(row['credits'] ?? row['aggregate_credits']);
  const result: MediaSummary[] = [];
  for (const group of [row['directors'], row['created_by'], row['actors'], row['cast'], row['guest_stars'],
    credits['cast'], row['crew'], credits['crew'], row['writers']]) {
    for (const person of rows(group)) {
      const item = new MediaSummary();
      item.source = source;
      item.kind = 'person';
      item.title = text(person, ['name', 'title', 'english_name']);
      item.id = text(person, ['id', 'celebrity_id']) ||
        text(person, ['uri', 'url']).match(/(?:celebrity|person)\/(\d+)/)?.[1] || '';
      if (item.id === '0') item.id = '';
      item.poster = source === '豆瓣' ? doubanPoster(person) : ImageProxy.tmdbImageUrl(text(person, ['profile_path']));
      item.cookie = text(person, ['cookie']);
      item.department = text(person, ['known_for_department', 'department']);
      item.overview = text(person, ['character', 'job', 'role']) || item.department;
      result.push(item);
    }
  }
  return uniqueMedia(result);
}

export class MediaDetails {
  title: string = '';
  original: string = '';
  date: string = '';
  rating: string = '';
  genres: string = '';
  regions: string = '';
  creators: string = '';
  cast: string = '';
  duration: string = '';
  summary: string = '';
  tagline: string = '';
  imdbId: string = '';
  poster: string = '';
  department: string = '';
  birthday: string = '';
  deathday: string = '';
  placeOfBirth: string = '';
  knownFor: MediaSummary[] = [];
  persons: MediaSummary[] = [];
  parts: MediaSummary[] = [];

  static fromJson(row: JsonMap, media: MediaSummary): MediaDetails {
    const detail = new MediaDetails();
    detail.title = text(row, ['title', 'name']);
    detail.original = text(row, ['original_title', 'original_name']) || names(row['foreign_name']) || names(row['also_known_as']);
    detail.date = text(row, ['release_date', 'first_air_date', 'air_date', 'year']);
    const rating = parseNumeric(mapOf(row['rating'])['value'] ?? row['vote_average'] ?? row['rating']);
    detail.rating = rating > 0 ? rating.toFixed(1) : '';
    detail.genres = names(row['genres']);
    detail.regions = names(row['countries']) || names(row['production_countries']) || names(row['origin_country']);
    detail.creators = names(row['directors']) || names(row['created_by']);
    detail.cast = names(row['actors']);
    detail.tagline = text(row, ['tagline']);
    detail.imdbId = text(row, ['imdb_id', 'imdbId', 'imdb', 'imdbID']) || text(mapOf(row['external_ids']), ['imdb_id', 'imdbId', 'imdb']);
    detail.summary = text(row, ['intro', 'overview', 'biography']) || names(row['description']);
    detail.poster = media.source === '豆瓣' ? doubanPoster(row) :
      ImageProxy.tmdbImageUrl(text(row, ['poster_path', 'profile_path', 'still_path']));
    detail.department = text(row, ['known_for_department', 'department']) || names(row['occupation']) || media.department;
    detail.birthday = text(row, ['birthday', 'birth_date']);
    detail.deathday = text(row, ['deathday']);
    detail.placeOfBirth = text(row, ['place_of_birth', 'birth_place']);
    const minutes = ModelsSafe.number(row, ['runtime']);
    const episodes = ModelsSafe.number(row, ['number_of_episodes', 'episodes_count', 'episode_count']);
    const count = ModelsSafe.number(row, ['number_of_seasons']);
    detail.duration = [minutes > 0 ? `${minutes} 分钟` : names(row['durations']), count > 0 ? `${count} 季` : '',
      episodes > 0 ? `${episodes} 集` : ''].filter(value => !!value).join(' · ');
    detail.parts = seriesParts(media.kind === 'season' ? row['episodes'] : row['seasons'], media, media.kind === 'season');
    if (media.kind !== 'person') {
      detail.persons = people(row, media.source);
    } else {
      const credits = mapOf(row['combined_credits']);
      const works = rows(row['known_for']).concat(rows(row['works']), rows(credits['cast']), rows(credits['crew']));
      detail.knownFor = uniqueMedia(media.knownFor.concat(media.source === '豆瓣' ?
        works.map(item => MediaSummary.douban(DoubanItem.fromSearch(item))) :
        MediaItem.fromList(works).filter(item => item.mediaType !== 'person').map(item => MediaSummary.tmdb(item))));
    }
    if (detail.imdbId) media.imdbId = detail.imdbId;
    return detail;
  }
}
