import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { SafeArea } from '../common/SafeArea';
import { Downloader, ModelsSafe } from '../model/Models';
import { FormField, FormHeader, FormSelect, FormSwitch } from './FormControls';
import { ActionLink, confirmAction } from './PageControls';

type JsonMap = Record<string, Object>;

@Component
export struct DownloaderEditor {
  initial: Downloader | null = null;
  close: () => void = () => {};
  saved: () => void = () => {};
  @State draft: Downloader = new Downloader();
  @State port: string = '';
  @State paths: string[] = [];
  @State error: string = '';
  @State busy: boolean = false;
  @State pathError: boolean = false;

  aboutToAppear(): void {
    if (this.initial) {
      this.draft = Downloader.fromJson(JSON.parse(JSON.stringify(this.initial)) as JsonMap);
      this.draft.torrentPath = this.initial.torrentPath;
      this.draft.url = this.initial.url;
      this.draft.sortId = this.initial.sortId;
      this.port = String(this.initial.port || '');
    }
    this.loadPaths();
  }

  private async loadPaths(): Promise<void> {
    try {
      const data = await Http.get<Object[]>(API.DOWNLOADER_PATHS);
      if (!Array.isArray(data)) throw new Error('路径格式异常');
      this.paths = Array.from(new Set<string>(data.map(value => {
        if (value && typeof value === 'object') {
          return ModelsSafe.str(value as JsonMap,
            ['path', 'save_path', 'savePath', 'download_dir', 'downloadDir', 'value', 'name']);
        }
        return String(value ?? '');
      }).filter(path => !!path)));
    } catch {
      this.pathError = true;
    }
  }

  private async save(): Promise<void> {
    if (this.busy) return;
    const d = this.draft;
    if (!d.name.trim() || !d.host.trim() || !d.username.trim() || !d.password) {
      this.error = '请填写名称、主机、用户名和密码';
      return;
    }
    if (!/^\d+$/.test(this.port) || Number(this.port) < 1 || Number(this.port) > 65535) {
      this.error = '端口范围为 1–65535';
      return;
    }
    if (!d.torrentPath.trim()) {
      this.error = '请指定种子路径';
      return;
    }
    if (/[\s\/?#]/.test(d.host.trim()) || (d.url.trim() && !/^https?:\/\/[^\s]+$/i.test(d.url.trim()))) {
      this.error = '主机只填写域名或 IP，外部地址需以 HTTP 或 HTTPS 开头';
      return;
    }
    const host = d.host.trim();
    const authority = host.includes(':') && !host.startsWith('[') ? `[${host}]` : host;
    const body: JsonMap = {
      'name': d.name.trim(), 'category': d.clientType === 'transmission' ? 'Tr' : 'Qb', 'protocol': d.protocol,
      'host': host, 'port': Number(this.port), 'username': d.username.trim(), 'password': d.password,
      'is_active': d.isActive, 'brush': d.brush, 'torrent_path': d.torrentPath.trim(), 'sort_id': d.sortId,
      'external_host': d.url.trim() || `${d.protocol}://${authority}:${this.port}`
    };
    this.busy = true;
    this.error = '';
    try {
      if (this.initial) {
        body['id'] = Number(this.initial.id);
        await Http.put<Object>(`${API.DOWNLOADER_LIST}/${this.initial.id}`, body);
      } else {
        await Http.post<Object>(API.DOWNLOADER_LIST, body);
      }
      this.saved();
    } catch (e) {
      this.error = e instanceof HttpError ? e.detail : '保存下载器失败';
    } finally {
      this.busy = false;
    }
  }

  private async remove(): Promise<void> {
    if (!this.initial || this.busy) return;
    if (!await confirmAction(this.getUIContext(), '删除下载器',
      `删除「${this.initial.name}」的连接配置后，使用该下载器的方案需要重新选择下载器。`, true)) return;
    this.busy = true;
    try {
      await Http.delete<Object>(`${API.DOWNLOADER_LIST}/${this.initial.id}`);
      this.saved();
    } catch (e) {
      this.error = e instanceof HttpError ? e.detail : '删除失败';
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: this.initial ? '编辑下载器' : '添加下载器', close: this.close })
      Scroll() {
        Column({ space: 12 }) {
          FormField({ label: '名称', value: this.draft.name, change: v => this.draft.name = v })
          FormSelect({ label: '客户端类型', values: ['qBittorrent', 'Transmission'],
            selectedIndex: this.draft.clientType === 'transmission' ? 1 : 0,
            change: i => this.draft.clientType = i === 1 ? 'transmission' : 'qbittorrent' })
          FormSelect({ label: '协议', values: ['HTTP', 'HTTPS'], selectedIndex: this.draft.protocol === 'https' ? 1 : 0,
            change: i => this.draft.protocol = i === 1 ? 'https' : 'http' })
          FormField({ label: '主机', value: this.draft.host, hint: '域名或 IP', change: v => this.draft.host = v })
          FormField({ label: '端口', value: this.port, type: InputType.Number, change: v => this.port = v })
          FormField({ label: '用户名', value: this.draft.username, change: v => this.draft.username = v })
          FormField({ label: '密码', value: this.draft.password, type: InputType.Password, change: v => this.draft.password = v })
          FormField({ label: '外部地址', hint: '留空按主机和端口生成', value: this.draft.url, change: v => this.draft.url = v })
          if (this.paths.length) {
            FormSelect({ label: '服务器目录', values: this.paths, selectedIndex: this.paths.indexOf(this.draft.torrentPath),
              change: i => this.draft.torrentPath = this.paths[i] })
          }
          FormField({ label: '种子路径', hint: this.pathError ? '目录加载失败，可手动填写' : '输入服务器上的目录',
            value: this.draft.torrentPath, change: v => this.draft.torrentPath = v })
          FormSwitch({ label: '启用下载器', checked: this.draft.isActive, change: v => this.draft.isActive = v })
          FormSwitch({ label: '刷流', checked: this.draft.brush, change: v => this.draft.brush = v })
          if (this.initial) {
            ActionLink({ label: '删除下载器', danger: true, action: () => this.remove() })
          }
        }.width('100%').padding({ bottom: 10 })
      }.layoutWeight(1).align(Alignment.Top)
      if (this.error) {
        Text(this.error).fontSize(13).fontColor(AppTheme.danger)
      }
      Button(this.busy ? '提交中…' : '保存').width('100%').height(44).backgroundColor(AppTheme.currentAccent)
        .onClick(() => this.save())
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
    }.width('100%').height('100%').backgroundColor(AppTheme.currentCardBackground)
    .padding({ left: 18, right: 18, top: 8, bottom: SafeArea.bottomPadding + 12 }).enabled(!this.busy)
  }
}
