import { AppTheme } from '../common/AppTheme';
import { API } from '../common/Api';
import { Http, HttpError } from '../common/Http';
import { SafeArea } from '../common/SafeArea';
import { PreloadService } from '../common/PreloadService';
import { QbRssService } from '../common/QbRssService';
import { Downloader, ModelsSafe } from '../model/Models';
import { QbArticle, QbRequest, QbRule, QbSource, qbArticles, qbPath, ruleName } from '../model/QbRss';
import { FormField, FormSelect, FormSwitch, FormHeader } from '../components/FormControls';
import { ActionLink, PageBar, TabStrip, confirmAction } from '../components/PageControls';
import { EmptyView, LoadingView } from '../components/Widgets';
import { ListSource } from '../common/ListSource';

type JsonMap = Record<string, Object>;

const EDIT_LABELS: Record<string, string> = {
  'folder': '新建文件夹', 'feed': '添加订阅源', 'url': '修改地址', 'move': '移动或改名',
  'new': '新建规则', 'edit': '编辑规则', 'rename': '重命名规则', 'matches': '匹配预览', 'article': '阅读文章'
};

@Entry
@Component
struct QbRssPage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @State devices: Downloader[] = [];
  @State device: string = '';
  @State tab: number = 0;
  @State processing: number = -1;
  @State auto: number = -1;
  @State sources: QbSource[] = [];
  @State collapsed: string[] = [];
  @State rules: QbRule[] = [];
  @State unread: boolean = false;
  @State filter: string = '';
  @State query: string = '';
  @State count: number = 0;
  @State loading: boolean = false;
  @State sourcesReady: boolean = false;
  @State rulesReady: boolean = false;
  @State busy: boolean = false;
  @State message: string = '';
  @State showPanel: boolean = false;
  @State action: string = '';
  @State path: string = '';
  @State value: string = '';
  @State draft: QbRule = new QbRule();
  @State preview: string[] = [];
  @State detail: QbArticle = new QbArticle({}, '');
  @State problem: string = '';
  @State version: number = 0;
  private articles: ListSource<QbArticle> = new ListSource();
  private api: QbRssService = new QbRssService();
  private serial: number = 0;
  private alive: boolean = true;
  private originalName: string = '';
  private leave: () => void = () => {
    this.alive = false;
    this.serial++;
    this.showPanel = false;
    this.devices = [];
    this.reset();
    this.message = '会话已结束，请返回重新登录';
  };

  aboutToAppear(): void {
    Http.addSessionCleanup(this.leave);
    const params = this.getUIContext().getRouter().getParams() as JsonMap;
    this.device = String(params?.['id'] ?? '');
    this.devices = PreloadService.getDownloaders().filter(d => d.clientType === 'qbittorrent' && !!d.id);
    this.load();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.serial++;
    Http.removeSessionCleanup(this.leave);
  }

  private reset(): void {
    this.sourcesReady = false;
    this.rulesReady = false;
    this.sources = [];
    this.rules = [];
    this.processing = -1;
    this.auto = -1;
    this.filter = '';
    this.query = '';
    this.collapsed = [];
    this.unread = false;
    this.updateArticles();
  }

  private async load(): Promise<void> {
    if (!this.alive) return;
    const serial = ++this.serial;
    this.loading = true;
    this.sourcesReady = false;
    this.rulesReady = false;
    this.message = '';
    try {
      if (!this.devices.some(d => d.id === this.device)) {
        const raw = await Http.get<JsonMap[]>(API.DOWNLOADER_LIST);
        if (serial !== this.serial) return;
        this.devices = raw.map(Downloader.fromJson).filter(d => d.clientType === 'qbittorrent' && !!d.id);
      }
      if (!this.devices.some(d => d.id === this.device)) throw new Error('请选择可用的 qBittorrent 实例');
      const id = this.device;
      const failures: string[] = [];
      await Promise.all([
        Http.get<JsonMap>(API.downloaderPreferences(id)).then(data => {
          if (serial !== this.serial) return;
          this.processing = data['rss_processing_enabled'] === undefined ? -1 :
            Number(ModelsSafe.bool(data, ['rss_processing_enabled']));
          this.auto = data['rss_auto_downloading_enabled'] === undefined ? -1 :
            Number(ModelsSafe.bool(data, ['rss_auto_downloading_enabled']));
        }).catch(() => {
          if (serial === this.serial) { this.processing = -1; this.auto = -1; }
          failures.push('开关');
        }),
        this.api.tree(id).then(data => {
          if (serial !== this.serial) return;
          this.sources = data;
          this.sourcesReady = true;
          if (!data.some(item => item.path === this.filter)) this.filter = '';
          this.updateArticles();
        }).catch(() => failures.push('订阅源')),
        this.api.rules(id).then(data => {
          if (serial !== this.serial) return;
          this.rules = data;
          this.rulesReady = true;
        }).catch(() => failures.push('规则'))
      ]);
      if (serial !== this.serial) return;
      this.version++;
      if (failures.length) this.message = failures.join('、') + '读取失败，请刷新后重试';
    } catch {
      if (serial === this.serial) this.message = '无法加载此下载器，请刷新重试';
    } finally {
      if (serial === this.serial) this.loading = false;
    }
  }

  private updateArticles(): void {
    const rows = qbArticles(this.sources, this.filter, this.query, this.unread);
    this.articles.replace(rows);
    this.count = rows.length;
  }

  private switchDevice(index: number): void {
    if (this.busy || !this.devices[index] || this.device === this.devices[index].id) return;
    this.device = this.devices[index].id;
    this.reset();
    this.load();
  }

  private async write(request: QbRequest, title: string, scope: string, danger: boolean = false): Promise<void> {
    if (this.busy || this.loading || !this.alive) return;
    const id = this.device;
    const name = this.devices.find(d => d.id === id)?.name ?? '';
    this.busy = true;
    this.problem = '';
    try {
      if (!await confirmAction(this.getUIContext(), title, name + ' · ' + scope, danger)) return;
      if (!this.alive || this.device !== id) return;
      await this.api.save(request);
      if (!this.alive) return;
      this.showPanel = false;
      this.getUIContext().getPromptAction().showToast({ message: '下载器已确认操作' });
      await this.load();
    } catch (e) {
      if (!this.alive) return;
      const error = e instanceof HttpError ? '操作未确认，请刷新后核对下载器' : (e as Error).message;
      if (this.showPanel) this.problem = error;
      else this.message = error;
    } finally {
      if (this.alive) this.busy = false;
    }
  }

  private toggle(key: string, current: number, label: string): void {
    if (current < 0) return;
    const on = current === 0;
    this.write(new QbRequest(this.device, 'PUT', key, { 'enabled': on }),
      (on ? '开启 ' : '关闭 ') + label, label + (on ? '将开启' : '将关闭') +
      (on ? '，已有规则可能触发下载。' : '。'), on);
  }

  private open(action: string, item?: QbSource, rule?: QbRule): void {
    this.action = action;
    this.problem = '';
    this.value = action === 'url' && item ? item.url : '';
    this.path = item?.path ?? '';
    this.originalName = rule?.name ?? '';
    this.draft = rule ? new QbRule(rule.name, rule.original) : new QbRule();
    this.showPanel = true;
  }

  private sourceAction(node: QbSource, action: string): void {
    try {
      const remove = action === 'remove';
      this.write(QbRequest.source(this.device, action, node.path), remove ? '确认删除' : '刷新订阅',
        node.path + (remove && node.folder ? ' 及其所有下级订阅' : ''), remove);
    } catch (e) { this.message = (e as Error).message; }
  }

  private changeRule(rule: QbRule, remove: boolean): void {
    try {
      if (remove) {
        this.write(new QbRequest(this.device, 'DELETE', 'rules', {}, rule.name), '删除规则', rule.name, true);
      } else {
        const copy = new QbRule(rule.name, rule.original);
        copy.enabled = !rule.enabled;
        this.write(new QbRequest(this.device, 'PUT', 'rules', copy.payload()),
          copy.enabled ? '启用规则' : '停用规则', rule.name + (copy.enabled ? '，可能自动下载匹配文章' : ''), copy.enabled);
      }
    } catch (e) { this.message = (e as Error).message; }
  }

  private async matchRule(rule: QbRule): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.message = '';
    try {
      const result = await this.api.matches(this.device, rule.name);
      if (this.alive) {
        this.preview = result;
        this.open('matches', undefined, rule);
      }
    } catch {
      if (this.alive) this.message = '读取匹配结果失败，请检查规则名称及版本';
    } finally {
      if (this.alive) this.busy = false;
    }
  }

  private save(): void {
    try {
      const title = EDIT_LABELS[this.action];
      if (this.action === 'article') {
        this.write(QbRequest.source(this.device, 'read', this.detail.source, this.detail.id), '标记已读', this.detail.title);
      } else if (['new', 'edit', 'rename'].includes(this.action)) {
        if (!this.rulesReady) throw new Error('请先刷新规则列表');
        const name = ruleName(this.draft.name);
        if (this.action !== 'edit' && this.rules.some(r => r.name === name)) throw new Error('规则名称已存在');
        const rename = this.action === 'rename';
        const body: JsonMap = rename ? { 'rule_name': this.originalName, 'new_rule_name': name } : this.draft.payload();
        this.write(new QbRequest(this.device, 'PUT', rename ? 'rules/rename' : 'rules', body), title,
          rename ? this.originalName + ' → ' + name : name + (this.draft.enabled ? '，启用后可能自动下载' : '，已停用'));
      } else {
        const request = QbRequest.source(this.device, this.action, this.path, this.value);
        const move = this.action === 'move';
        const dest = move ? qbPath(this.value) : qbPath(this.path);
        if (this.action !== 'url' && this.sources.some(n => n.path === dest)) throw new Error('目标路径已存在');
        this.write(request, title, move ? this.path + ' → ' + dest : dest);
      }
    } catch (e) { this.problem = (e as Error).message; }
  }

  @Builder
  private ruleForm() {
    FormField({ label: '规则名称', value: this.draft.name, editable: this.action !== 'edit', change: v => this.draft.name = v })
    if (this.action !== 'rename') {
      FormSwitch({ label: '启用规则', checked: this.draft.enabled, change: v => this.draft.enabled = v })
      FormField({ label: '必须包含', value: this.draft.include, change: v => this.draft.include = v })
      FormField({ label: '不得包含', value: this.draft.exclude, change: v => this.draft.exclude = v })
      FormSwitch({ label: '使用正则表达式', checked: this.draft.regex, change: v => this.draft.regex = v })
      FormSwitch({ label: '智能剧集过滤', checked: this.draft.smart, change: v => this.draft.smart = v })
      FormField({ label: '剧集过滤', value: this.draft.episodes, change: v => this.draft.episodes = v })
      FormField({ label: '优先级', value: this.draft.priority, change: v => this.draft.priority = v })
      FormField({ label: '忽略天数', value: this.draft.days, type: InputType.Number, change: v => this.draft.days = v })
      Text('适用订阅源 · ' + this.draft.feeds.length).fontSize(14).fontColor(AppTheme.currentTextPrimary)
      if (!this.sourcesReady) {
        Text('订阅源读取失败，现有选择将保留').fontColor(AppTheme.danger).fontSize(13)
      } else if (!this.sources.some(item => !!item.url)) {
        Text('暂无可选订阅源').fontColor(AppTheme.currentTextMuted).fontSize(13)
      }
      ForEach(this.sources.filter(item => this.sourcesReady && !!item.url), (item: QbSource) => {
        FormSwitch({ label: item.path, checked: this.draft.feeds.includes(item.url), change: v => {
          const others = this.draft.feeds.filter(url => url !== item.url);
          this.draft.feeds = v ? others.concat([item.url]) : others;
        } })
      }, (item: QbSource) => item.path)
    }
  }

  @Builder
  private editor() {
    Column({ space: 12 }) {
      FormHeader({ title: EDIT_LABELS[this.action], actionLabel: ['matches', 'article'].includes(this.action) ? '关闭' : '取消',
        close: () => this.showPanel = false })
      Scroll() {
        Column({ space: 12 }) {
          if (this.action === 'matches') {
            Text(this.originalName + ' · ' + this.preview.length + ' 条').fontSize(15).fontColor(AppTheme.currentTextPrimary)
            if (!this.preview.length) {
              Text('暂无匹配文章').fontSize(14).fontColor(AppTheme.currentTextMuted)
            }
            ForEach(this.preview, (title: string) => {
              Text(title).fontSize(14).fontColor(AppTheme.currentTextPrimary).width('100%')
            }, (_: string, i: number) => String(i))
          } else if (this.action === 'article') {
            Text(this.detail.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
              .copyOption(CopyOptions.LocalDevice)
            Text(this.detail.source + ' · ' + this.detail.date).fontSize(12).fontColor(AppTheme.currentTextMuted)
            Text(this.detail.description || '暂无正文').fontSize(14).fontColor(AppTheme.currentTextSecondary)
              .copyOption(CopyOptions.LocalDevice)
          } else if (['new', 'edit', 'rename'].includes(this.action)) {
            this.ruleForm()
          } else {
            FormField({ label: '完整路径', value: this.path, hint: '文件夹/名称',
              editable: this.action === 'folder' || this.action === 'feed', change: v => this.path = v })
            if (this.action === 'move') {
              FormField({ label: '新路径（含名称）', value: this.value, change: v => this.value = v })
            } else if (this.action !== 'folder') {
              FormField({ label: '订阅地址', type: InputType.Password, value: this.value, hint: 'https://…',
                change: v => this.value = v })
            }
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: 4 })
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(206) }).width('100%').align(Alignment.TopStart)
      if (this.problem) {
        Text(this.problem).fontColor(AppTheme.danger).fontSize(13).maxLines(3)
      }
      if (this.action !== 'matches' && (this.action !== 'article' || !this.detail.read && !!this.detail.id)) {
        ActionLink({ label: this.busy ? '处理中…' : this.action === 'article' ? '标记已读' : '保存',
          selected: true, action: () => this.save() })
      }
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).enabled(!this.busy)
    .padding({ left: 16, right: 16, top: 10, bottom: SafeArea.bottomPadding + 12 })
  }

  @Builder
  private tree() {
    Row({ space: 10 }) {
      ActionLink({ label: '新建文件夹', inline: true, action: () => this.open('folder') })
      ActionLink({ label: '添加订阅源', inline: true, selected: true, action: () => this.open('feed') })
    }.width('100%')
    if (!this.sources.length) {
      EmptyView('暂无 RSS 订阅源')
    } else {
      List({ space: 8 }) {
        ForEach(this.sources.filter(node => !this.collapsed.some(path => node.path.startsWith(path + '\\'))),
          (node: QbSource) => {
          ListItem() {
            Column({ space: 9 }) {
              Row({ space: 8 }) {
                Text(node.folder ? (this.collapsed.includes(node.path) ? '▸' : '▾') : 'RSS')
                  .fontColor(AppTheme.currentAccent).fontSize(node.folder ? 18 : 12)
                Text(node.name).layoutWeight(1).maxLines(2).fontSize(15).fontWeight(FontWeight.Medium)
                  .fontColor(AppTheme.currentTextPrimary)
                if (!node.folder) {
                  Text(node.error ? '源错误' : node.loading ? '更新中' : node.articles.length + ' 篇')
                    .fontSize(12).fontColor(node.error ? AppTheme.danger : AppTheme.currentTextMuted)
                }
              }.width('100%').constraintSize({ minHeight: 36 }).onClick(() => {
                if (node.folder) {
                  this.collapsed = this.collapsed.includes(node.path) ?
                    this.collapsed.filter(v => v !== node.path) : this.collapsed.concat([node.path]);
                } else {
                  this.filter = node.path;
                  this.query = '';
                  this.unread = false;
                  this.updateArticles();
                  this.tab = 1;
                }
              })
              Scroll() {
                Row({ space: 8 }) {
                  ActionLink({ label: '刷新源', inline: true, action: () => this.sourceAction(node, 'refresh') })
                  if (!node.folder) {
                    ActionLink({ label: '修改地址', inline: true, action: () => this.open('url', node) })
                  }
                  ActionLink({ label: '移动', inline: true, action: () => this.open('move', node) })
                  ActionLink({ label: '删除', danger: true, inline: true, action: () => this.sourceAction(node, 'remove') })
                }
              }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start).scrollBar(BarState.Off)
            }.width('100%').padding({ left: 12 + Math.min(node.depth, 6) * 12, right: 12, top: 6, bottom: 12 })
            .backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
          }
        }, (node: QbSource) => this.version + ':' + node.path)
      }.width('100%').layoutWeight(1)
    }
  }

  @Builder
  private articleList() {
    Row({ space: 8 }) {
      TextInput({ text: this.query, placeholder: '筛选文章标题' }).height(38).layoutWeight(1)
        .fontSize(14).backgroundColor(AppTheme.currentCardBackground).fontColor(AppTheme.currentTextPrimary)
        .cancelButton({ style: CancelButtonStyle.INPUT }).onChange(q => { this.query = q; this.updateArticles(); })
      ActionLink({ label: '仅未读', inline: true, selected: this.unread,
        action: () => { this.unread = !this.unread; this.updateArticles(); } })
    }.width('100%')
    Row({ space: 10 }) {
      Text((this.filter || '全部来源') + ' · ' + this.count + ' 篇').fontSize(13).fontColor(AppTheme.currentTextSecondary)
        .layoutWeight(1).maxLines(2)
      if (this.filter) {
        ActionLink({ label: '全部来源', inline: true, action: () => { this.filter = ''; this.updateArticles(); } })
      }
    }.width('100%')
    if (!this.count) {
      EmptyView('暂无匹配文章')
    } else {
      List({ space: 8 }) {
        LazyForEach(this.articles, (item: QbArticle) => {
          ListItem() {
            Column({ space: 6 }) {
              Text(item.title).fontSize(15).maxLines(3).fontWeight(item.read ? FontWeight.Normal : FontWeight.Bold)
                .fontColor(item.read ? AppTheme.currentTextSecondary : AppTheme.currentTextPrimary)
              Text((item.read ? '已读' : '未读') + ' · ' + item.source + ' · ' + item.date)
                .fontSize(12).fontColor(AppTheme.currentTextMuted)
            }.width('100%').alignItems(HorizontalAlign.Start).padding(12)
            .backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
            .onClick(() => { this.detail = item; this.open('article'); })
          }
        }, (_: QbArticle, index: number) => this.articles.version + ':' + index)
      }.layoutWeight(1).width('100%')
    }
  }

  @Builder
  private ruleList() {
    ActionLink({ label: '新建规则', selected: true, inline: true, action: () => this.open('new') })
    if (!this.rules.length) {
      EmptyView('暂无下载规则')
    } else {
      List({ space: 8 }) {
        ForEach(this.rules, (rule: QbRule) => {
          ListItem() {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                Text(rule.name).layoutWeight(1).fontSize(15).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
                ActionLink({ label: rule.enabled ? '停用' : '启用', inline: true, action: () => this.changeRule(rule, false) })
              }.width('100%')
              Text((rule.enabled ? '已启用' : '已停用') + ' · ' + rule.feeds.length + ' 个源 · 包含 ' + (rule.include || '不限'))
                .maxLines(2).fontSize(13).fontColor(AppTheme.currentTextMuted)
              Scroll() {
                Row({ space: 8 }) {
                  ActionLink({ label: '编辑', inline: true, action: () => this.open('edit', undefined, rule) })
                  ActionLink({ label: '重命名', inline: true, action: () => this.open('rename', undefined, rule) })
                  ActionLink({ label: '匹配预览', inline: true, action: () => this.matchRule(rule) })
                  ActionLink({ label: '删除', danger: true, inline: true, action: () => this.changeRule(rule, true) })
                }
              }.width('100%').scrollable(ScrollDirection.Horizontal).align(Alignment.Start).scrollBar(BarState.Off)
            }.width('100%').padding(12).alignItems(HorizontalAlign.Start)
            .backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
          }
        }, (rule: QbRule) => this.version + ':' + rule.name)
      }.layoutWeight(1).width('100%')
    }
  }

  private stateText(state: number): string { return state < 0 ? '未知' : state === 1 ? '开' : '关'; }

  build() {
    Column({ space: 10 }) {
      PageBar({ title: '内置 RSS', actionLabel: '刷新', busy: this.loading || this.busy, action: () => this.load() })
      Column({ space: 12 }) {
        FormSelect({ label: 'qBittorrent 下载器', values: this.devices.map(d => d.name),
          selectedIndex: this.devices.findIndex(item => item.id === this.device), change: i => this.switchDevice(i) })
        Row({ space: 8 }) {
          ActionLink({ label: 'RSS 处理 · ' + this.stateText(this.processing), selected: this.processing === 1,
            disabled: this.processing < 0 || this.loading, action: () => this.toggle('processing', this.processing, 'RSS 处理') })
            .layoutWeight(1).width('100%')
          ActionLink({ label: '自动下载 · ' + this.stateText(this.auto), selected: this.auto === 1,
            disabled: this.auto < 0 || this.loading, action: () => this.toggle('auto-download', this.auto, '自动下载') })
            .layoutWeight(1).width('100%')
        }.width('100%')
      }.padding(12).backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
      TabStrip({ labels: ['订阅源', '文章', '下载规则'], active: this.tab, select: i => this.tab = i })
      if (this.message) {
        Text(this.message).fontSize(13).fontColor(AppTheme.danger).width('100%')
      }
      if (this.loading) {
        LoadingView()
      } else if (this.tab === 2 ? !this.rulesReady : !this.sourcesReady) {
        ActionLink({ label: '重试', inline: true, action: () => this.load() })
      } else if (this.tab === 0) {
        this.tree()
      } else if (this.tab === 1) {
        this.articleList()
      } else {
        this.ruleList()
      }
    }.width('100%').height('100%').alignItems(HorizontalAlign.Start).enabled(!this.busy)
    .padding({ left: 14, right: 14, bottom: SafeArea.bottomPadding + 8 }).backgroundColor(AppTheme.currentBackground)
    .bindSheet(this.showPanel, this.editor(), { radius: AppTheme.sheetRadius, height: SheetSize.FIT_CONTENT,
      showClose: false, backgroundColor: AppTheme.currentCardBackground, onDisappear: () => {
        this.showPanel = false;
        this.value = '';
        this.problem = '';
      } })
  }
}
