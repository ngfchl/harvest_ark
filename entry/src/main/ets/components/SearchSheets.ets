import { LengthMetrics } from '@kit.ArkUI';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { SiteInfo } from '../model/Models';
import { FILTER_GROUPS, ResourceFilter, SearchSettings, SearchTorrent } from '../model/SearchModels';

@Component
export struct SearchChip {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @Prop label: string = '';
  @Prop selected: boolean = false;
  @Prop disabled: boolean = false;
  action: () => void = () => {};

  build() {
    Button(this.label, { type: ButtonType.Normal })
      .fontSize(13).fontWeight(this.selected ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.selected ? AppTheme.onAccent : AppTheme.chipText)
      .backgroundColor(this.selected ? AppTheme.currentAccent : AppTheme.chipBackground)
      .border({ width: 1, color: this.selected ? AppTheme.navigationAccent : AppTheme.chipBorder })
      .padding({ left: 12, right: 12 }).height(32).borderRadius(AppTheme.radiusButton)
      .responseRegion(AppTheme.touchRegion(32)).accessibilitySelected(this.selected)
      .enabled(!this.disabled).opacity(this.disabled ? 0.45 : 1)
      .onClick(() => this.action())
  }
}

@Component
export struct SearchToggle {
  @Prop label: string = '';
  @Prop checked: boolean = false;
  change: (value: boolean) => void = () => {};

  build() {
    Row() {
      Text(this.label).fontSize(14).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.checked }).selectedColor(AppTheme.currentAccent)
        .onChange(value => this.change(value))
    }.width('100%')
  }
}

@Builder
export function SheetHeader(title: string, close: () => void) {
  Row() {
    Text(title).fontSize(18).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
    Text('取消').fontSize(14).fontColor(AppTheme.currentTextSecondary).padding(8).onClick(() => close())
  }.width('100%')
}

function toggleValue(values: string[], value: string): string[] {
  return values.includes(value) ? values.filter(item => item !== value) : values.concat([value]);
}

@Component
export struct SearchSettingsSheet {
  settings: SearchSettings = new SearchSettings();
  @Prop sites: SiteInfo[] = [];
  @Prop siteStatus: string = '';
  reload: () => void = () => {};
  close: () => void = () => {};
  save: (settings: SearchSettings) => void = () => {};
  @State count: number = 5;
  @State sitesEnabled: boolean = true;
  @State siteIds: string[] = [];
  @State query: string = '';

  aboutToAppear(): void {
    this.count = this.settings.maxCount;
    this.sitesEnabled = this.settings.sitesEnabled;
    this.siteIds = this.settings.sites.slice();
  }

  private available(): SiteInfo[] {
    return this.sites.filter(site => site.available && site.searchTorrents && site.id > 0 && !!site.site);
  }

  private visible(): SiteInfo[] {
    return this.available().filter(site => `${site.nickname} ${site.site} ${site.url}`.toLowerCase().includes(this.query.trim().toLowerCase()));
  }

  private setSiteIds(ids: string[]): void {
    this.siteIds = ids.slice();
  }

  private randomSites(): void {
    const ids = this.available().map(site => String(site.id));
    for (let index = ids.length - 1; index > 0; index--) {
      const other = Math.floor(Math.random() * (index + 1));
      const previous = ids[index];
      ids[index] = ids[other];
      ids[other] = previous;
    }
    this.setSiteIds(ids.slice(0, this.count || ids.length));
  }

  private apply(): void {
    const settings = new SearchSettings();
    settings.maxCount = this.count;
    settings.sitesEnabled = this.sitesEnabled;
    const available = this.available().map(site => String(site.id));
    settings.sites = this.siteStatus ? this.siteIds : this.siteIds.filter(id => available.includes(id));
    this.save(settings);
  }

  build() {
    Column({ space: 14 }) {
      SheetHeader('资源搜索设置', this.close)
      Row({ space: 12 }) {
        Text('最多搜索站点').fontSize(14).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
        SearchChip({ label: '−', selected: false, action: () => this.count = Math.max(0, this.count - 1) })
        Text(this.count ? `${this.count}` : '全部').fontSize(14).fontColor(AppTheme.currentTextPrimary)
        SearchChip({ label: '＋', selected: false, action: () => this.count++ })
        SearchChip({ label: '不限', selected: this.count === 0, action: () => this.count = 0 })
      }.width('100%')
      SearchToggle({ label: `指定站点 · 已选 ${this.siteIds.length}`, checked: this.sitesEnabled, change: value => this.sitesEnabled = value })
      Text('仅列出可用且已开启搜索的站点。关闭或不选择时，由服务器决定搜索范围。')
        .fontSize(12).fontColor(AppTheme.currentTextMuted).width('100%')
      if (this.sitesEnabled) {
        TextInput({ text: this.query, placeholder: '按名称、别名或网址查找' }).height(40).fontSize(14)
          .backgroundColor(AppTheme.currentBackground).fontColor(AppTheme.currentTextPrimary)
          .onChange(value => this.query = value)
        Row({ space: 8 }) {
          SearchChip({ label: '全选', selected: false, action: () => this.setSiteIds(this.available().map(site => String(site.id))) })
          SearchChip({ label: '清空', selected: false, action: () => this.setSiteIds([]) })
          SearchChip({ label: '随机', selected: false, action: () => this.randomSites() })
          Blank()
          SearchChip({ label: '刷新', selected: false, action: this.reload })
        }.width('100%')
        Scroll() {
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
            if (this.siteStatus || this.visible().length === 0) {
              Text(this.siteStatus || '没有匹配的可搜索站点').fontSize(13).fontColor(AppTheme.currentTextMuted)
            }
            ForEach(this.visible(), (site: SiteInfo) => {
              SearchChip({ label: site.nickname || site.site, selected: this.siteIds.includes(String(site.id)), action: () => {
                this.setSiteIds(toggleValue(this.siteIds, String(site.id)));
              } })
            }, (site: SiteInfo) => `${site.id}:${site.nickname}`)
          }.width('100%')
        }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(355) }).align(Alignment.TopStart)
      }
      Button('保存设置').width('100%').height(44).backgroundColor(AppTheme.currentAccent).onClick(() => this.apply())
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).padding({ left: 20, right: 20, top: 12, bottom: SafeArea.bottomPadding + 12 })
    .backgroundColor(AppTheme.currentCardBackground)
  }
}

@Component
export struct ResourceFilterSheet {
  filter: ResourceFilter = new ResourceFilter();
  items: SearchTorrent[] = [];
  siteLabel: (id: string) => string = id => id;
  close: () => void = () => {};
  apply: (filter: ResourceFilter) => void = () => {};
  @State choices: string[] = [];
  @State seededOnly: boolean = false;
  @State excludeHR: boolean = false;
  @State minSize: string = '';
  @State maxSize: string = '';
  private facets: string[] = [];

  aboutToAppear(): void {
    this.choices = this.filter.choices.slice();
    this.seededOnly = this.filter.seededOnly;
    this.excludeHR = this.filter.excludeHR;
    this.minSize = this.filter.minSize;
    this.maxSize = this.filter.maxSize;
    const facets = new Set<string>();
    this.items.forEach(item => item.facets.forEach(value => facets.add(value)));
    this.facets = Array.from(facets).sort();
  }

  private validRange(): boolean {
    const min = Number(this.minSize);
    const max = Number(this.maxSize);
    return Number.isFinite(min) && Number.isFinite(max) && min >= 0 && (!this.maxSize || min <= max);
  }

  private save(): void {
    const filter = new ResourceFilter();
    filter.choices = this.choices;
    filter.seededOnly = this.seededOnly;
    filter.excludeHR = this.excludeHR;
    filter.minSize = this.minSize;
    filter.maxSize = this.maxSize;
    this.apply(filter);
  }

  private groupValues(group: string): string[] {
    return this.facets.filter(value => value.startsWith(`${group}:`));
  }

  @Builder
  private sizeInput(value: string, label: string, change: (value: string) => void) {
    TextInput({ text: value, placeholder: label }).type(InputType.NUMBER_DECIMAL).layoutWeight(1)
      .fontSize(14).fontColor(AppTheme.currentTextPrimary).backgroundColor(AppTheme.currentBackground).onChange(change)
  }

  build() {
    Column({ space: 12 }) {
      SheetHeader('筛选资源', this.close)
      Scroll() {
        Column({ space: 12 }) {
          SearchToggle({ label: '仅有做种', checked: this.seededOnly, change: value => this.seededOnly = value })
          SearchToggle({ label: '不看 H&R', checked: this.excludeHR, change: value => this.excludeHR = value })
          Row({ space: 8 }) {
            this.sizeInput(this.minSize, '最小 GiB', value => this.minSize = value)
            Text('至').fontSize(13).fontColor(AppTheme.currentTextSecondary)
            this.sizeInput(this.maxSize, '最大 GiB', value => this.maxSize = value)
          }
          if (!this.validRange()) {
            Text('请输入有效的大小范围').fontColor(AppTheme.danger).fontSize(12)
          }
          ForEach(FILTER_GROUPS, (group: string) => {
            if (this.groupValues(group).length) {
              Text(group).fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
              Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
                ForEach(this.groupValues(group), (value: string) => {
                  SearchChip({ label: group === '站点' ? this.siteLabel(value.substring(3)) : value.substring(group.length + 1), selected: this.choices.includes(value), action: () => { this.choices = toggleValue(this.choices, value); } })
                }, (value: string) => value)
              }.width('100%')
            }
          }, (group: string) => group)
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(165) }).align(Alignment.TopStart)
      Row({ space: 12 }) {
        Button('重置').height(44).layoutWeight(1).backgroundColor(AppTheme.currentBackground).fontColor(AppTheme.currentTextSecondary)
          .onClick(() => this.apply(new ResourceFilter()))
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
          Button('应用筛选').height(44).layoutWeight(1).backgroundColor(AppTheme.currentAccent)
          .enabled(this.validRange()).onClick(() => this.save())
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
      }.width('100%')
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).padding({ left: 20, right: 20, top: 12, bottom: SafeArea.bottomPadding + 12 })
    .backgroundColor(AppTheme.currentCardBackground)
  }
}
