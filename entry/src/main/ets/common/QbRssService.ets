import { Http } from './Http';
import { API } from './Api';
import { QbRequest, QbRule, QbSource, qbMatches, ruleName } from '../model/QbRss';

type JsonMap = Record<string, Object>;

export class QbRssService {
  private pending: boolean = false;

  async tree(id: string): Promise<QbSource[]> {
    const raw = await Http.get<JsonMap>(API.QB_RSS + '/' + id, { 'with_data': 'true' });
    return QbSource.tree(raw);
  }

  async rules(id: string): Promise<QbRule[]> {
    const raw = await Http.get<JsonMap>(API.QB_RSS + '/rules/' + id);
    return QbRule.list(raw);
  }

  async matches(id: string, name: string): Promise<string[]> {
    const path = API.QB_RSS + '/rules/matching/' + id + '/' + encodeURIComponent(ruleName(name));
    return qbMatches(await Http.get<Object>(path));
  }

  async save(request: QbRequest): Promise<void> {
    if (this.pending) throw new Error('正在提交，请勿重复操作');
    this.pending = true;
    try {
      let result: JsonMap;
      if (request.method === 'PUT') result = await Http.put<JsonMap>(request.path, request.body);
      else if (request.method === 'POST') result = await Http.post<JsonMap>(request.path, request.body);
      else if (request.method === 'DELETE') {
        result = await Http.delete<JsonMap>(request.path, Object.keys(request.body).length ? request.body : undefined);
      } else throw new Error('操作类型无效');
      request.check(result);
    } finally {
      this.pending = false;
    }
  }
}
