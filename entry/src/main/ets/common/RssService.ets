import { API } from './Api';
import { Http, HttpError } from './Http';
import { RssEntry, RssKind, RssRunResult, RSS_PATHS } from '../model/Rss';

export class RssService {
  static path(kind: RssKind, id: number = 0): string {
    return `${API.SUB_RSS}/${RSS_PATHS[kind]}` + (id > 0 ? `/${id}` : '');
  }

  static async list(kind: RssKind): Promise<RssEntry[]> {
    return RssEntry.list(await Http.get<Object>(RssService.path(kind)));
  }

  static async save(kind: RssKind, item: RssEntry): Promise<void> {
    const path = RssService.path(kind, item.id);
    if (item.id > 0) await Http.put<Object>(path, item.payload(kind));
    else await Http.post<Object>(path, item.payload(kind));
  }

  static async preview(kind: RssKind, id: number): Promise<RssEntry[]> {
    const path = RssService.path(kind, id) + '/preview';
    let raw: Object;
    if (kind === RssKind.Subscription) {
      try {
        raw = await Http.post<Object>(path, undefined, { 'limit': '20' });
      } catch (error) {
        if (!(error instanceof HttpError) || ![404, 405].includes(error.statusCode)) {
          throw new Error(error instanceof Error ? error.message : '预览失败');
        }
        raw = await Http.get<Object>(path, { 'limit': '20' });
      }
    } else {
      raw = await Http.get<Object>(path);
    }
    return RssEntry.list(raw);
  }

  static async run(id: number): Promise<RssRunResult[]> {
    const raw = await Http.post<Object>(API.SUB_RSS + '/run' + (id > 0 ? `/${id}` : ''));
    return RssRunResult.list(raw);
  }
}
