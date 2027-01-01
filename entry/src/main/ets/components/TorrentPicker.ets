import { AppTheme } from '../common/AppTheme';
import { Torrent } from '../model/Models';
import { FormHeader } from './FormControls';
import { ActionLink } from './PageControls';

@ComponentV2
export struct TorrentPicker {
  @Require @Param title: string;
  @Require @Param targets: Torrent[];
  @Event choose: (item: Torrent) => void = () => {};
  @Event close: () => void = () => {};
  @Local query: string = '';

  private rows(): Torrent[] {
    const query = this.query.trim().toLowerCase();
    return this.targets.filter(item => !query || item.name.toLowerCase().includes(query) ||
      item.hashString.toLowerCase().includes(query));
  }

  build() {
    Column({ space: 10 }) {
      FormHeader({ title: this.title, actionLabel: '关闭', close: this.close })
      TextInput({ text: this.query, placeholder: '搜索种子名称或哈希' }).height(42).fontSize(14)
        .backgroundColor(AppTheme.currentBackground).borderRadius(AppTheme.radiusButton)
        .onChange(value => this.query = value)
      if (!this.rows().length) Text('没有匹配的种子').fontSize(13).fontColor(AppTheme.currentTextSecondary)
      List({ space: 8 }) {
        Repeat<Torrent>(this.rows()).each((row: RepeatItem<Torrent>) => {
          ListItem() {
            Row({ space: 10 }) {
              Column({ space: 4 }) {
                Text(row.item.name).fontSize(14).fontColor(AppTheme.currentTextPrimary).maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (row.item.hashString) {
                  Text(row.item.hashString).fontSize(11).fontColor(AppTheme.currentTextMuted)
                    .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              ActionLink({ label: '选择', inline: true, action: () => this.choose(row.item) })
            }.width('100%').padding(10).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentBackground)
          }
        }).key((item: Torrent) => item.identity).virtualScroll()
      }.width('100%').constraintSize({ maxHeight: 380 }).scrollBar(BarState.Auto)
    }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 16 })
  }
}
