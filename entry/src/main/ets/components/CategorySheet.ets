import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { SafeArea } from '../common/SafeArea';
import { DownloadCategory, tagNames } from '../model/TorrentPush';
import { FormField, FormHeader } from './FormControls';
import { ActionLink, TabStrip, confirmAction } from './PageControls';

type JsonMap = Record<string, Object>;

@Component
export struct CategorySheet {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  downloaderId: string = '';
  close: () => void = () => {};
  @State categories: DownloadCategory[] = [];
  @State tab: number = 0;
  @State name: string = '';
  @State path: string = '';
  @State editing: boolean = false;
  @State busy: boolean = false;
  @State error: string = '';

  aboutToAppear(): void {
    this.load();
  }

  private endpoint(): string {
    return (this.tab === 0 ? API.DOWNLOADER_CATEGORY : API.DOWNLOADER_TAGS) + '/' + this.downloaderId;
  }

  private reset(): void {
    this.name = '';
    this.path = '';
    this.editing = false;
    this.error = '';
  }

  private async load(): Promise<void> {
    this.busy = true;
    this.error = '';
    try {
      const raw = await Http.get<Object>(this.endpoint());
      this.categories = this.tab === 0 ? DownloadCategory.parse(raw) : tagNames(raw).map(tag => {
        const item = new DownloadCategory();
        item.name = tag;
        return item;
      });
    } catch (e) {
      this.error = e instanceof HttpError ? e.detail : '加载失败';
    } finally {
      this.busy = false;
    }
  }

  private async change(remove?: string): Promise<void> {
    if (this.busy) return;
    const name = remove || this.name.trim();
    if (!name) {
      this.error = '名称不能为空';
      return;
    }
    if (remove && !await confirmAction(this.getUIContext(), '确认删除', `从下载器删除「${name}」？`, true)) return;
    this.busy = true;
    const body: JsonMap = {};
    body[this.tab === 0 ? 'category' : 'tag'] = name;
    if (!remove && this.tab === 0) body['save_path'] = this.path.trim();
    try {
      if (remove) await Http.delete<Object>(this.endpoint(), body);
      else if (this.editing) await Http.put<Object>(this.endpoint(), body);
      else await Http.post<Object>(this.endpoint(), body);
      this.reset();
      await this.load();
    } catch (e) {
      this.error = e instanceof HttpError ? e.detail : '操作失败';
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: 'qBittorrent 分类与标签', actionLabel: '完成', close: this.close })
      TabStrip({ labels: ['分类', '标签'], active: this.tab, select: i => {
        this.tab = i;
        this.categories = [];
        this.reset();
        this.load();
      } })
      FormField({ label: this.tab ? '标签名称' : '分类名称', value: this.name, editable: !this.editing,
        change: v => this.name = v })
      if (!this.tab) {
        FormField({ label: '保存路径', value: this.path, change: v => this.path = v })
      }
      Row({ space: 8 }) {
        ActionLink({ label: this.editing ? '保存修改' : '添加', selected: true, action: () => this.change() })
        if (this.editing) {
          ActionLink({ label: '取消编辑', action: () => this.reset() })
        }
        Blank()
        ActionLink({ label: '刷新', action: () => this.load() })
      }.width('100%')
      if (this.error) {
        Text(this.error).fontColor(AppTheme.danger).fontSize(13)
      }
      if (this.busy) {
        LoadingProgress().height(36).width(36)
      } else if (!this.categories.length) {
        Text(this.tab ? '暂无标签' : '暂无分类').fontSize(14).fontColor(AppTheme.currentTextMuted)
      } else {
        List({ space: 10 }) {
          ForEach(this.categories, (item: DownloadCategory) => {
            ListItem() {
              Row({ space: 8 }) {
                Column({ space: 4 }) {
                  Text(item.name).fontSize(15).fontColor(AppTheme.currentTextPrimary)
                  if (item.path) {
                    Text(item.path).fontSize(12).fontColor(AppTheme.currentTextMuted)
                  }
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                if (!this.tab) {
                  ActionLink({ label: '编辑', action: () => {
                    this.name = item.name;
                    this.path = item.path;
                    this.editing = true;
                  } })
                }
                ActionLink({ label: '删除', danger: true, action: () => this.change(item.name) })
              }.width('100%').padding({ top: 6, bottom: 6 })
            }
          }, (item: DownloadCategory) => JSON.stringify([this.tab, item.name, item.path]))
        }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(425) })
      }
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(AppTheme.currentCardBackground)
    .padding({ left: 18, right: 18, top: 8, bottom: SafeArea.bottomPadding + 12 }).enabled(!this.busy)
  }
}
