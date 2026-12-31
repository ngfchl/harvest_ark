import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { TorrentChoices, TorrentFilter, TORRENT_SORTS, TORRENT_STATES } from '../model/TorrentFilter';
import { FormHeader, FormSelect, FormSwitch } from './FormControls';
import { ActionLink } from './PageControls';

@Component
export struct TorrentFilterSheet {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @State draft: TorrentFilter = new TorrentFilter();
  choices: TorrentChoices = new TorrentChoices([]);
  apply: (filter: TorrentFilter) => void = () => {};
  close: () => void = () => {};

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: '筛选与排序', close: this.close })
      Scroll() {
        Column({ space: 14 }) {
          FormSelect({ label: '状态', values: TORRENT_STATES, selectedIndex: this.draft.state,
            change: i => this.draft.state = i })
          FormSelect({ label: '分类或保存目录', values: this.choices.categories, hint: this.draft.category,
            selectedIndex: this.draft.category ? this.choices.categories.indexOf(this.draft.category) : 0,
            change: i => this.draft.category = i ? this.choices.categories[i] : '' })
          FormSelect({ label: '标签', values: this.choices.labels, hint: this.draft.label,
            selectedIndex: this.draft.label ? this.choices.labels.indexOf(this.draft.label) : 0,
            change: i => this.draft.label = i ? this.choices.labels[i] : '' })
          FormSelect({ label: 'Tracker', values: this.choices.trackers, hint: this.draft.tracker,
            selectedIndex: this.draft.tracker ? this.choices.trackers.indexOf(this.draft.tracker) : 0,
            change: i => this.draft.tracker = i ? this.choices.trackers[i] : '' })
          FormSelect({ label: '排序', values: TORRENT_SORTS, selectedIndex: this.draft.sort,
            change: i => this.draft.sort = i })
          if (this.draft.sort) {
            FormSwitch({ label: '降序排列', checked: this.draft.descending, change: v => this.draft.descending = v })
          }
        }.padding({ bottom: 8 })
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(135) })
      Row({ space: 12 }) {
        ActionLink({ label: '全部重置', inline: true, action: () => this.apply(new TorrentFilter()) })
        ActionLink({ label: '应用', inline: true, selected: true, action: () => this.apply(this.draft.copy()) })
      }.width('100%').justifyContent(FlexAlign.End)
    }.padding({ top: 12, left: 16, right: 16, bottom: SafeArea.bottomPadding + 12 })
    .backgroundColor(AppTheme.currentCardBackground).constraintSize({ maxHeight: SafeArea.sheetMaxHeight })
  }
}
