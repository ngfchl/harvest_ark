import { common } from '@kit.AbilityKit';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { DataTransfer } from '../common/DataTransfer';
import { API } from '../common/Api';
import { Http } from '../common/Http';
import { SiteConfig } from '../model/SiteConfig';
import { SiteTemplate, templateText, basicTemplate } from '../model/SiteTemplate';
import { ActionLink, confirmAction, TabStrip } from './PageControls';
import { FormField, FormHeader, FormSelect, FormSwitch } from './FormControls';

@Component
export struct SiteTemplateSheet {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  configs: SiteConfig[] = [];
  close: () => void = () => {};
  saved: () => void = () => {};
  @State tab: number = 0;
  @State chosen: number = 0;
  @State name: string = '';
  @State urls: string = '';
  @State code: string = '';
  @State message: string = '';
  @State error: string = '';
  @State busy: boolean = false;
  @State overwrite: boolean = false;
  private dirty: boolean = false;
  private disposed: boolean = false;

  aboutToAppear(): void {
    const preferred = this.configs.findIndex(c => c.name === 'NP模板');
    this.load(preferred >= 0 ? preferred + 1 : this.configs.length ? 1 : 0);
  }

  aboutToDisappear(): void {
    this.disposed = true;
  }

  private async load(index: number): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      if (this.dirty && !await confirmAction(this.getUIContext(), '切换模板', '未保存的编辑将被替换。是否继续？')) return;
      this.message = '';
      this.error = '';
      const config = this.configs[index - 1];
      let code = basicTemplate();
      if (config) {
        try {
          code = templateText(await Http.get<Object>(API.WEBSITE_LIST + '/' + encodeURIComponent(config.name)));
          if (!code) throw new Error('空模板');
        } catch {
          if (this.disposed) return;
          code = templateText({ 'name': config.name, 'url': config.urls, 'nickname': config.nickname,
            'type': config.type, 'structure': config.structure } as Record<string, Object>);
          this.message = '未取得完整模板，已使用列表中的基础字段，请补充规则';
        }
      }
      if (this.disposed) return;
      this.code = code;
      this.chosen = index;
      this.dirty = false;
      this.overwrite = false;
      const model = new SiteTemplate(code);
      this.name = model.name;
      this.urls = model.urls.join('\n');
      this.tab = 0;
    } catch (e) {
      this.tab = 1;
      this.error = e instanceof Error ? e.message : '模板加载失败';
    } finally {
      if (!this.disposed) this.busy = false;
    }
  }

  private select(tab: number): boolean {
    try {
      this.error = '';
      this.message = '';
      if (this.tab === 0) this.code = new SiteTemplate(this.code).withBasics(this.name, this.urls.split('\n'));
      const data = new SiteTemplate(this.code);
      this.name = data.name;
      this.urls = data.urls.join('\n');
      if (tab === 2) {
        data.validate();
        this.message = `${data.fields.length} 个字段 · ${data.levels} 个等级 · ${data.name}.toml`;
      }
      this.tab = tab;
      return true;
    } catch (e) {
      this.error = e instanceof Error ? e.message : '请检查配置';
      return false;
    }
  }

  private async save(upload: boolean): Promise<void> {
    if (this.busy || !this.select(2)) return;
    this.busy = true;
    const filename = this.name + '.toml';
    const ctx = this.getUIContext();
    const transfer = new DataTransfer(ctx.getHostContext() as common.UIAbilityContext);
    try {
      if (upload && !await confirmAction(ctx, '保存站点配置', filename +
        (this.overwrite ? ' 将覆盖同名文件，确认继续？' : ' 将上传到当前服务器，已存在的文件会跳过。'), this.overwrite)) return;
      if (this.disposed || !await transfer.saveTemplate(filename, this.code, upload, this.overwrite)) return;
      this.dirty = false;
      this.message = upload ? '已保存到服务器' : '已导出 ' + filename;
      if (upload) this.saved();
    } catch (e) {
      if (!this.disposed) this.error = e instanceof Error ? e.message : '配置保存失败';
    } finally {
      if (!this.disposed) this.busy = false;
    }
  }

  private edited(): void {
    this.dirty = true;
    this.error = '';
    this.message = '';
    this.overwrite = false;
  }

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: '生成站点配置', actionLabel: '关闭', close: async () => {
        if (!this.dirty || await confirmAction(this.getUIContext(), '关闭编辑器', '是否放弃尚未保存的内容？')) this.close();
      } })
      TabStrip({ labels: ['基础信息', '编辑 TOML', '校验预览'], active: this.tab, select: i => this.select(i) })
      if (this.busy) {
        LoadingProgress().width(26).height(26)
      }
      if (this.error || this.message) {
        Text(this.error || this.message).width('100%').fontSize(13).fontColor(this.error ? AppTheme.danger : AppTheme.currentTextSecondary)
      }
      if (this.tab === 0) {
        Scroll() {
          Column({ space: 14 }) {
            FormSelect({ label: '配置模板', values: ['空白模板'].concat(this.configs.map(c => c.name)), selectedIndex: this.chosen,
              change: index => this.load(index) })
            FormField({ label: '配置名称（同时用作文件名）', value: this.name, change: v => { this.name = v; this.edited(); } })
            FormField({ label: '站点地址（每行一个）', value: this.urls, multiline: true, change: v => { this.urls = v; this.edited(); } })
            Text('在「编辑 TOML」中调整页面、解析规则和等级。校验覆盖字段格式、地址和重复等级，规则效果需在站点验证。')
              .fontSize(13).fontColor(AppTheme.currentTextSecondary)
            Button('编辑 TOML').width('100%').height(44).backgroundColor(AppTheme.currentAccent).onClick(() => this.select(1))
              .type(ButtonType.Normal)
              .borderRadius(AppTheme.radiusButton)
          }.width('100%')
        }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(238) }).width('100%').align(Alignment.Top)
      } else if (this.tab === 1) {
        TextArea({ text: this.code }).width('100%').constraintSize({ maxHeight: SafeArea.sheetBodyHeight(238) }).fontFamily('monospace').fontSize(13)
          .backgroundColor(AppTheme.currentSurface).fontColor(AppTheme.currentTextPrimary)
          .onChange(v => { this.code = v; this.edited(); })
        Button('校验并预览').width('100%').height(44).backgroundColor(AppTheme.currentAccent).onClick(() => this.select(2))
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      } else {
        Scroll() {
          Text(this.code).fontFamily('monospace').fontSize(13).fontColor(AppTheme.currentTextPrimary)
            .copyOption(CopyOptions.InApp).width('100%').wordBreak(WordBreak.BREAK_ALL)
        }.width('100%').constraintSize({ maxHeight: SafeArea.sheetBodyHeight(238) }).align(Alignment.Top)
        FormSwitch({ label: '覆盖服务器同名文件', checked: this.overwrite, change: v => this.overwrite = v })
        Row({ space: 12 }) {
          ActionLink({ label: '导出文件', grow: true, action: () => this.save(false) }).layoutWeight(1).width('100%')
          ActionLink({ label: '保存到服务器', danger: this.overwrite, grow: true, action: () => this.save(true) }).layoutWeight(1).width('100%')
        }
      }
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).padding({ left: 16, right: 16, bottom: SafeArea.bottomPadding + 12 })
    .backgroundColor(AppTheme.currentCardBackground).enabled(!this.busy)
  }
}
