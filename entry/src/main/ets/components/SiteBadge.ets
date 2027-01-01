import { AppConfig } from '../common/AppConfig';
import { Http } from '../common/Http';
import { SiteIconLoader } from '../common/SiteIconLoader';
import { AppTheme } from '../common/AppTheme';

@Component
export struct SiteBadge {
  @Prop @Watch('reload') name: string = '';
  @Prop color: string = '';
  @Prop @Watch('reload') siteUrl: string = '';
  @Prop @Watch('reload') configLogo: string = '';
  @Prop privacy: boolean = false;
  @State index: number = 0;
  @State pixel: PixelMap | null = null;
  private serial: number = 0;
  private urls: string[] = [];

  aboutToAppear(): void {
    Http.addSessionCleanup(SiteIconLoader.clear);
    this.reload();
  }

  aboutToDisappear(): void {
    this.serial++;
    Http.removeSessionCleanup(SiteIconLoader.clear);
  }

  private reload(): void {
    const name = this.name.trim();
    this.serial++;
    this.index = 0;
    this.pixel = null;
    this.urls = [];
    if (name && AppConfig.baseUrl) {
      this.urls = this.urls.concat(['png', 'gif', 'jpg', 'jpeg', 'webp', 'ico'].map(ext =>
        AppConfig.apiUrl('/local/icons/' + encodeURIComponent(name) + '.' + ext)));
    }
    if (this.configLogo && !this.urls.includes(this.configLogo)) this.urls.push(this.configLogo);
    const siteUrl = this.siteUrl.trim();
    if (/^https?:\/\//i.test(siteUrl)) {
      const base = siteUrl.replace(/\/+$/, '');
      ['favicon.ico', 'favicon.png', 'apple-touch-icon.png'].forEach(path => this.urls.push(base + '/' + path));
    }
    this.loadCandidate();
  }

  private loadCandidate(): void {
    const serial = this.serial;
    const address = this.urls[this.index];
    if (!address || this.privacy) return;
    SiteIconLoader.load(address, address.startsWith(AppConfig.baseUrl + '/')).then(pixel => {
      if (serial !== this.serial) return;
      if (pixel) this.pixel = pixel;
      else {
        this.index++;
        this.loadCandidate();
      }
    }).catch(() => {
      if (serial !== this.serial) return;
      this.index++;
      this.loadCandidate();
    });
  }

  build() {
    Stack() {
      Text(this.privacy ? '·' : (this.name.trim()[0] || '?').toUpperCase()).fontWeight(FontWeight.Bold)
        .fontSize(16).fontColor(Color.White)
      if (!this.privacy && this.pixel) {
        Image(this.pixel).width('100%').height('100%').objectFit(ImageFit.Cover)
      }
    }.width(34).height(34).borderRadius(17).clip(true)
      .backgroundColor(/^#[\da-f]{6}$/i.test(this.color) ? this.color : AppTheme.currentAccent)
  }
}
