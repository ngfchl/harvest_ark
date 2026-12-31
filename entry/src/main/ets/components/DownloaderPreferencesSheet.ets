import { API } from '../common/Api';
import { Http } from '../common/Http';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { DownloaderPreferences, PreferenceField, WEEKDAYS } from '../model/DownloaderPreferences';
import { FormField, FormHeader, FormSelect, FormSwitch } from './FormControls';
import { ActionLink, RetryPanel, TabStrip, confirmAction } from './PageControls';

type JsonMap = Record<string, Object>;

@Component
export struct DownloaderPreferencesSheet {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  downloaderId: string = '';
  transmission: boolean = false;
  close: () => void = () => {};
  saved: () => void = () => {};
  @State loading: boolean = false;
  @State saving: boolean = false;
  @State error: string = '';
  @State group: number = 0;
  @State groups: string[] = [];
  @State fields: PreferenceField[] = [];
  @State changed: number = 0;
  @State dayMask: number = 0;
  private form: DownloaderPreferences | null = null;
  private alive: boolean = true;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.load();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.form = null;
  }

  private async load(): Promise<void> {
    if (this.loading) return;
    this.loading = true;
    this.error = '';
    try {
      const raw = await Http.get<JsonMap>(API.downloaderPreferences(this.downloaderId));
      if (!this.alive) return;
      this.form = new DownloaderPreferences(raw, this.transmission);
      this.groups = this.form.groups;
      this.dayMask = Number(this.form.get('alt-speed-time-day'));
      this.select(Math.max(0, this.groups.indexOf(this.transmission ? '存储' : '下载')));
    } catch {
      this.error = '获取偏好失败，请检查下载器连接及版本';
    } finally {
      if (this.alive) this.loading = false;
    }
  }

  private select(index: number): void {
    if (this.fields.length) this.scroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
    this.group = index;
    this.fields = this.form?.fields.filter(field => field.group === this.groups[index]) ?? [];
  }

  private value(field: PreferenceField): string {
    return this.form?.get(field.key) ?? '';
  }

  private change(field: PreferenceField, value: string): void {
    this.form?.change(field.key, value);
    this.changed = this.form?.count ?? 0;
    this.error = '';
  }

  private async save(): Promise<void> {
    if (!this.form || this.saving || !this.changed) return;
    this.saving = true;
    this.error = '';
    try {
      const body = this.form.payload();
      const keys = Object.keys(body);
      if (!keys.length) throw new Error('没有需要保存的变更');
      const labels = this.form.fields.filter(f => keys.includes(f.key)).map(f => f.label).join('、');
      if (!await confirmAction(this.getUIContext(), '保存 ' + keys.length + ' 项偏好',
        '将修改' + labels + '。网络或 WebUI 设置变更可能中断连接，确认继续？')) return;
      if (!this.alive) return;
      const result = await Http.put<JsonMap>(API.downloaderPreferences(this.downloaderId), body);
      if (result?.['ok'] === false) throw new Error('下载器拒绝了本次修改');
      if (!this.alive) return;
      this.getUIContext().getPromptAction().showToast({ message: '已提交 ' + keys.length + ' 项偏好' });
      this.saved();
    } catch (error) {
      if (this.alive) this.error = error instanceof Error ? error.message : '保存失败，请检查连接';
    } finally {
      if (this.alive) this.saving = false;
    }
  }

  @Builder
  private weekdays() {
    Column({ space: 8 }) {
      Text('重复日期').fontSize(13).fontColor(AppTheme.currentTextSecondary)
      Row({ space: 4 }) {
        ForEach(WEEKDAYS, (label: string, day: number) => {
          Button(label, { type: ButtonType.Normal }).layoutWeight(1).height(40).padding(0).fontSize(14)
            .borderRadius(AppTheme.radiusButton)
            .backgroundColor((this.dayMask & (1 << day)) ? AppTheme.currentAccent : AppTheme.currentSurface)
            .fontColor((this.dayMask & (1 << day)) ? AppTheme.onAccent : AppTheme.currentTextSecondary)
            .accessibilityText('周' + label + ((this.dayMask & (1 << day)) ? ' 已选' : ' 未选'))
            .onClick(() => {
              this.form?.toggleDay(day);
              this.changed = this.form?.count ?? 0;
              this.dayMask = Number(this.form?.get('alt-speed-time-day'));
              this.error = '';
            })
        }, (day: string) => day)
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: (this.transmission ? 'Transmission' : 'qBittorrent') + ' 偏好', close: this.close })
      if (this.loading) {
        LoadingProgress().height(44).width(44).color(AppTheme.currentAccent)
      } else if (!this.groups.length) {
        RetryPanel({ message: this.error, retry: () => this.load() })
      } else {
        TabStrip({ labels: this.groups, active: this.group, select: i => this.select(i) })
        Scroll(this.scroller) {
          Column({ space: 14 }) {
            ForEach(this.fields, (field: PreferenceField) => {
              if (field.kind === 'switch') {
                FormSwitch({ label: field.label, checked: this.value(field) === 'true',
                  change: value => this.change(field, String(value)) })
              } else if (field.kind === 'days') {
                this.weekdays()
              } else if (field.choices.length) {
                FormSelect({ label: field.label, values: field.names, hint: this.value(field),
                  selectedIndex: field.choices.indexOf(this.value(field)),
                  change: i => this.change(field, field.choices[i]) })
              } else {
                FormField({ label: field.label, value: this.value(field), multiline: field.kind === 'lines',
                  hint: field.kind === 'password' ? '留空保留原密码' : (field.kind === 'time' ? 'HH:MM' : ''),
                  type: field.kind === 'password' ? InputType.Password : InputType.Normal,
                  change: value => this.change(field, value) })
              }
            }, (field: PreferenceField) => field.key)
          }.width('100%').padding({ bottom: 12 })
        }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(247) }).align(Alignment.Top).width('100%')
        if (this.error) {
          Text(this.error).fontSize(13).fontColor(AppTheme.danger).maxLines(3)
        }
        ActionLink({ label: this.saving ? '提交中…' : (this.changed ? '保存修改（' + this.changed + '）' : '保存修改'),
          selected: true, disabled: !this.changed || this.saving, action: () => this.save() })
      }
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(AppTheme.currentCardBackground)
    .padding({ left: 18, right: 18, top: 8, bottom: SafeArea.bottomPadding + 12 }).enabled(!this.saving)
  }
}
