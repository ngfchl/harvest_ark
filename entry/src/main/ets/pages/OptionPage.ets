import { promptAction } from '@kit.ArkUI';
import { Http, HttpError } from '../common/Http';
import { API } from '../common/Api';
import { SafeArea } from '../common/SafeArea';
import { AccessControl } from '../common/AccessControl';
import { AppTheme } from '../common/AppTheme';
import { LoadingView } from '../components/Widgets';
import { PageBar, TabStrip, RetryPanel, ActionLink } from '../components/PageControls';
import { FormField, FormSwitch } from '../components/FormControls';
import { ToolPanel } from '../components/ToolPanel';
import { OPTION_DEFS, OptionItem, OptionFieldDef, OptionSwitchDef } from '../model/Options';
import { Clipboard } from '../common/Clipboard';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';

type JsonMap = Record<string, Object>;

@Component
struct OptionCard {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  item: OptionItem = new OptionItem(OPTION_DEFS[0]);
  @State expanded: boolean = false;
  @State saving: boolean = false;
  @State error: string = '';
  @State active: boolean = true;
  @State exists: boolean = false;

  aboutToAppear(): void {
    this.active = this.item.active;
    this.expanded = this.item.expanded;
    this.exists = this.item.id > 0;
  }

  private async save(): Promise<void> {
    if (this.saving) return;
    this.saving = true;
    this.error = '';
    try {
      const body = this.item.payload();
      if (this.item.id) {
        await Http.put<Object>(`${API.OPTION_OPERATE}/${this.item.id}`, body);
      } else {
        const result = await Http.post<JsonMap>(API.OPTION_OPERATE, body);
        this.item.id = Number(result?.['id'] ?? 0);
        if (!this.item.id) {
          const all = await Http.get<JsonMap[]>(API.OPTION_OPERATE);
          this.item.id = Number(all.find(v => v['name'] === this.item.definition.name)?.['id'] ?? 0);
        }
        if (!this.item.id) throw new Error('已提交，请重新加载以确认创建结果');
        this.exists = true;
      }
      promptAction.showToast({ message: '配置已保存' });
    } catch (e) {
      this.error = e instanceof Error ? e.message : '保存失败';
    } finally {
      this.saving = false;
    }
  }

  private inputType(key: string): InputType {
    if (/password|secret|token|api_key|device_key|^key$/.test(key)) return InputType.Password;
    return ['limit', 'count', 'max_count'].includes(key) ? InputType.Number : InputType.Normal;
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(this.item.definition.title).fontSize(16).fontWeight(FontWeight.Medium).layoutWeight(1)
          .fontColor(AppTheme.currentTextPrimary)
        Text(!this.exists ? '未配置' : this.active ? '启用' : '停用').fontColor(AppTheme.currentTextMuted).fontSize(12)
        Text(this.expanded ? '收起' : '展开').fontSize(14).fontColor(AppTheme.currentAccent)
      }.height(44).width('100%').onClick(() => {
        this.expanded = !this.expanded;
        this.item.expanded = this.expanded;
      })
      if (this.expanded && this.item.parseError) {
        Text('服务端返回的配置格式异常，已停用本项编辑以保护原有数据。')
          .fontColor(AppTheme.danger).fontSize(13)
      } else if (this.expanded) {
        if (this.item.definition.saveable) {
          FormSwitch({ label: '启用配置', checked: this.active, change: v => { this.item.active = v; this.active = v; } })
        }
        ForEach(this.item.definition.fields, (field: OptionFieldDef) => {
          FormField({ label: field.label, type: this.inputType(field.key),
            value: this.item.text(field.key),
            editable: this.item.definition.saveable, multiline: field.multiline && this.inputType(field.key) !== InputType.Password,
            change: v => this.item.value[this.item.fieldKey(field.key)] = v })
        }, (field: OptionFieldDef) => field.key)
        ForEach(this.item.definition.switches, (sw: OptionSwitchDef) => {
          FormSwitch({ label: sw.label, checked: this.item.checked(sw.key),
            change: v => this.item.value[sw.key] = v })
        }, (sw: OptionSwitchDef) => sw.key)
        if (this.error) {
          Text(this.error).fontSize(13).fontColor(AppTheme.danger)
        }
        if (this.item.definition.saveable) {
          Button(this.saving ? '正在保存…' : '保存').width('100%').height(44).backgroundColor(AppTheme.currentAccent)
            .onClick(() => this.save())
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        } else {
          Text('此配置由服务端同步，只读。').fontColor(AppTheme.currentTextMuted).fontSize(13)
        }
      }
    }.width('100%').padding({ left: 16, right: 16, top: 6, bottom: this.expanded ? 16 : 6 })
    .borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground).enabled(!this.saving)
  }
}

@Entry
@Component
struct OptionPage {
  @State options: OptionItem[] = [];
  @State loading: boolean = true;
  @State error: string = '';
  @State tab: number = 0;
  @State query: string = '';
  @State visible: boolean = true;
  @State botRevision: number = 0;

  onPageShow(): void {
    this.visible = true;
  }

  onPageHide(): void {
    this.visible = false;
  }

  // 只更新只读的扫码结果，保留其他配置卡片上尚未提交的输入。
  private async syncBot(): Promise<boolean> {
    try {
      const raw = await Http.get<JsonMap[]>(API.OPTION_OPERATE);
      const row = raw.find(value => value['name'] === 'wechat_bot_push');
      const definition = OPTION_DEFS.find(def => def.name === 'wechat_bot_push');
      if (!row || !definition) return false;
      const bot = new OptionItem(definition, row);
      if (!bot.value['token'] || !bot.value['to_uid']) return false;
      bot.expanded = this.options.find(item => item.definition.name === definition.name)?.expanded ?? false;
      this.botRevision++;
      this.options = this.options.map(item => item.definition.name === definition.name ? bot : item);
      return true;
    } catch {
      return false;
    }
  }

  aboutToAppear(): void {
    if (!AccessControl.enterPage(this.getUIContext())) return;
    this.load();
  }

  private listScroller: ListScroller = new ListScroller();

  @Builder
  private optionSwipeStart(item: OptionItem) {
    ListSwipeAction('复制', false, false, () => performSwipeAction(this.listScroller, async () => { await Clipboard.copy(item.definition.title); }))
  }

  @Builder
  private optionSwipeEnd(item: OptionItem) {
    ListSwipeAction('刷新', false, this.loading, () => performSwipeAction(this.listScroller, () => this.load()))
  }

  private async load(): Promise<void> {
    this.error = '';
    this.loading = true;
    try {
      const raw = await Http.get<JsonMap[]>(API.OPTION_OPERATE);
      if (!Array.isArray(raw)) throw new Error('配置列表格式异常');
      const items = OPTION_DEFS.map(def => new OptionItem(def, raw.find(row => row['name'] === def.name)));
      this.options = items.filter(item => item.id > 0).concat(items.filter(item => !item.id));
    } catch (e) {
      this.error = e instanceof HttpError ? e.detail : '配置加载失败';
    } finally {
      this.loading = false;
    }
  }

  private visibleOptions(): OptionItem[] {
    const q = this.query.trim().toLowerCase();
    return this.options.filter(item => (item.definition.title + item.definition.name).toLowerCase().includes(q));
  }

  build() {
    Column() {
      PageBar({ title: '设置中心' })
      TabStrip({ labels: ['后端配置', '常用工具'], active: this.tab, select: i => this.tab = i })
      Column({ space: 10 }) {
        if (this.loading) {
          LoadingView()
        } else if (this.error) {
          RetryPanel({ message: this.error, retry: () => this.load() })
        } else {
          TextInput({ text: this.query, placeholder: '查找配置项' }).height(42).fontSize(14)
            .fontColor(AppTheme.currentTextPrimary).backgroundColor(AppTheme.currentCardBackground)
            .onChange(v => this.query = v)
          if (!this.visibleOptions().length) {
            Text('未找到匹配的配置').fontColor(AppTheme.currentTextMuted).margin({ top: 24 })
          }
          ListRefresh({ refresh: () => this.load() }) {
          List({ space: 10, scroller: this.listScroller }) {
            ForEach(this.visibleOptions(), (option: OptionItem) => {
              ListItem() { OptionCard({ item: option }) }.swipeAction({ start: this.optionSwipeStart(option), end: this.optionSwipeEnd(option), edgeEffect: SwipeEdgeEffect.Spring })
            }, (option: OptionItem) => option.definition.name === 'wechat_bot_push' ?
              `wechat_bot_push-${this.botRevision}` : option.definition.name)
          }.width('100%').height('100%')
          }
        }
      }.layoutWeight(1).width('100%').padding({ left: 14, right: 14, bottom: SafeArea.bottomPadding + 12 })
      .visibility(this.tab === 0 ? Visibility.Visible : Visibility.None)
      ToolPanel({ active: this.tab === 1 && this.visible, syncConfig: () => this.syncBot() }).layoutWeight(1).visibility(this.tab === 1 ? Visibility.Visible : Visibility.None)
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
  }
}
