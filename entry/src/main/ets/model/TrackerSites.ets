import { SiteConfig } from './SiteConfig';
import { SiteInfo } from './Models';
import { canonicalTrackerHost, registrableTrackerDomain, trackerHostAliases } from './TrackerHost';

function hosts(value: string): string[] {
  return value.split(/[\s,;|]+/).map(canonicalTrackerHost).filter(host => !!host);
}

function siteAliases(site: SiteInfo, config: SiteConfig | undefined, fallback: string): string[] {
  const values = [site.site, site.nickname, site.name, config?.name ?? '', config?.nickname ?? '', fallback];
  const result: string[] = [];
  values.forEach(value => {
    const normalized = value.trim().toLowerCase().replace(/[^a-z0-9]/g, '');
    if (normalized.length >= 3 && !result.includes(normalized)) result.push(normalized);
  });
  return result;
}

export class TrackerSiteMatch {
  name: string;
  host: string;
  constructor(name: string, host: string) {
    this.name = name;
    this.host = host;
  }
}

class TrackerCandidate {
  name: string;
  host: string;
  aliases: string[];
  constructor(name: string, host: string, aliases: string[]) {
    this.name = name;
    this.host = host;
    this.aliases = aliases;
  }
}

export class TrackerSiteMatcher {
  private candidates: TrackerCandidate[] = [];

  constructor(sites: SiteInfo[], configs: SiteConfig[]) {
    const seen = new Set<string>();
    const add = (name: string, host: string, aliases: string[]): void => {
      const normalized = canonicalTrackerHost(host);
      const key = name + ':' + normalized;
      if (!normalized || seen.has(key)) return;
      seen.add(key);
      this.candidates.push(new TrackerCandidate(name, normalized, aliases));
    };
    for (const config of configs) {
      const label = config.nickname.trim() || config.name.trim();
      if (!label) continue;
      const aliases = siteAliases(new SiteInfo(), config, label);
      hosts(config.tracker).forEach(host => add(label, host, aliases));
      config.urls.forEach(address => hosts(address).forEach(host => add(label, host, aliases)));
    }
    for (const site of sites) {
      const config = SiteConfig.forBrowser(site, configs);
      const label = site.nickname.trim() || site.site.trim() || site.name.trim();
      if (!label) continue;
      const aliases = siteAliases(site, config, label);
      const raw = (config?.tracker ?? '') + ' ' + (config?.urls.join(' ') ?? '') + ' ' + site.mirror + ' ' + site.url;
      hosts(raw).forEach(host => add(label, host, aliases));
    }
    this.candidates.sort((a, b) => b.host.length - a.host.length);
  }

  display(value: string): string {
    return this.match(value)?.name || canonicalTrackerHost(value) || value;
  }

  match(value: string): TrackerSiteMatch | null {
    const inputHosts = hosts(value);
    for (const host of inputHosts) {
      for (const candidate of this.candidates) {
        if (host === candidate.host || host.endsWith('.' + candidate.host) ||
          candidate.host.endsWith('.' + host)) return new TrackerSiteMatch(candidate.name, candidate.host);
      }
    }
    // 站点的不同 Tracker 常使用兄弟域名，例如 p.site.cc 与 tracker.site.cc。
    for (const host of inputHosts) {
      const domain = registrableTrackerDomain(host);
      if (domain) {
        const candidate = this.candidates.find(item => registrableTrackerDomain(item.host) === domain);
        if (candidate) return new TrackerSiteMatch(candidate.name, candidate.host);
      }
    }
    // pttime.org、pttime.fun 等镜像可由站点英文名称或昵称识别。
    for (const host of inputHosts) {
      const aliases = trackerHostAliases(host);
      const candidate = this.candidates.find(item => item.aliases.some(alias => aliases.includes(alias)));
      if (candidate) return new TrackerSiteMatch(candidate.name, candidate.host);
    }
    return null;
  }
}
