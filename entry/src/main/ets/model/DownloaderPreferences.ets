import { ModelsSafe } from './Models';

type JsonMap = Record<string, Object>;

export class PreferenceField {
  group: string;
  key: string;
  label: string;
  kind: string;
  choices: string[];
  names: string[];
  constructor(group: string, key: string, label: string, kind: string = 'switch',
    choices: string[] = [], names: string[] = []) {
    this.group = group;
    this.key = key;
    this.label = label;
    this.kind = kind;
    this.choices = choices;
    this.names = names;
  }

  get factor(): number {
    if (this.kind === 'kib') return 1024;
    if (this.kind === 'mib') return 1048576;
    return 1;
  }

  display(value: Object): string {
    if (this.kind === 'password') return '';
    if (this.kind === 'time') {
      const minutes = Number(value);
      return String(Math.floor(minutes / 60)).padStart(2, '0') + ':' + String(minutes % 60).padStart(2, '0');
    }
    if (this.factor > 1) return String(Number(value) / this.factor);
    if (this.kind === 'switch') return String(ModelsSafe.bool({ 'value': value }, ['value']));
    return String(value);
  }

  encode(input: string): Object {
    if (this.kind === 'password') return input;
    const value = input.trim();
    if (this.kind === 'text' || this.kind === 'lines') return value;
    if (this.kind === 'required') {
      if (!value) throw new Error(this.label + '不能为空');
      return value;
    }
    if (this.kind === 'switch') {
      if (!['true', 'false'].includes(value)) throw new Error(this.label + '开关值无效');
      return value === 'true';
    }
    if (this.choices.length) {
      if (!this.choices.includes(value)) throw new Error('请选择' + this.label);
      return this.kind === 'enum' ? Number(value) : value;
    }
    if (this.kind === 'time') {
      if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(value)) throw new Error(this.label + '请使用 HH:MM 格式');
      return Number(value.slice(0, 2)) * 60 + Number(value.slice(3));
    }
    const n = Number(value) * this.factor;
    const decimal = this.kind === 'ratio';
    if (!/^-?\d+(\.\d+)?$/.test(value) || !Number.isFinite(n) || (!decimal && !Number.isSafeInteger(n))) {
      throw new Error('请检查' + this.label + '的数值');
    }
    let min = 0;
    let max = 2147483647;
    if (this.kind === 'positive' || this.kind === 'port') min = 1;
    if (this.kind === 'port' || this.kind === 'optionalPort') max = 65535;
    if (this.kind === 'hour') max = 23;
    if (this.kind === 'minute') max = 59;
    if (this.kind === 'days') max = 127;
    if (this.kind === 'percent') max = 100;
    if (this.kind === 'byte') max = 255;
    if (this.kind === 'unlimited' || this.key === 'max_ratio') min = -1;
    if (n < min || n > max || (n < 0 && n !== -1)) {
      throw new Error(this.label + '应在 ' + min + ' 到 ' + max / this.factor + ' 之间');
    }
    return n;
  }
}

export const WEEKDAYS: string[] = ['日', '一', '二', '三', '四', '五', '六'];

// 对应 Flutter 两个下载器设置对话框的保存字段。只展示当前客户端提供的项。
export const QB_FIELDS: PreferenceField[] = [
  new PreferenceField('行为', 'confirm_torrent_deletion', '删除前确认'),
  new PreferenceField('行为', 'confirm_torrent_recheck', '重新校验前确认'),
  new PreferenceField('行为', 'file_log_enabled', '启用文件日志'),
  new PreferenceField('行为', 'file_log_path', '日志路径', 'text'),
  new PreferenceField('行为', 'file_log_max_size', '最大日志大小（KiB）', 'positive'),
  new PreferenceField('行为', 'file_log_backup_enabled', '备份日志'),
  new PreferenceField('行为', 'file_log_delete_old', '删除旧日志'),
  new PreferenceField('行为', 'file_log_age', '保留时间', 'int'),
  new PreferenceField('行为', 'file_log_age_type', '时间单位', 'enum', ['0', '1', '2'], ['天', '月', '年']),
  new PreferenceField('行为', 'performance_warning', '性能警告'),
  new PreferenceField('行为', 'status_bar_external_ip', '状态栏显示外部 IP'),
  new PreferenceField('下载', 'torrent_content_layout', '内容布局', 'choice', ['Original', 'Subfolder', 'NoSubfolder'], ['原始', '子文件夹', '无子文件夹']),
  new PreferenceField('下载', 'add_to_top_of_queue', '添加到队列顶部'),
  new PreferenceField('下载', 'add_stopped_enabled', '添加后暂停'),
  new PreferenceField('下载', 'torrent_stop_condition', '停止条件', 'choice', ['None', 'MetadataReceived', 'FilesChecked'], ['无', '收到元数据', '校验完成']),
  new PreferenceField('下载', 'merge_trackers', '合并重复种子的 Tracker'),
  new PreferenceField('下载', 'preallocate_all', '预分配磁盘空间'),
  new PreferenceField('下载', 'incomplete_files_ext', '未完成文件添加扩展名'),
  new PreferenceField('下载', 'use_unwanted_folder', '使用未选文件夹'),
  new PreferenceField('下载', 'auto_tmm_enabled', '默认自动管理'),
  new PreferenceField('下载', 'category_changed_tmm_enabled', '分类变化时重新定位'),
  new PreferenceField('下载', 'save_path_changed_tmm_enabled', '保存路径变化时重新定位'),
  new PreferenceField('下载', 'torrent_changed_tmm_enabled', '种子路径变化时重新定位'),
  new PreferenceField('下载', 'use_subcategories', '使用子分类'),
  new PreferenceField('下载', 'use_category_paths_in_manual_mode', '手动管理时使用分类路径'),
  new PreferenceField('下载', 'save_path', '默认保存路径', 'required'),
  new PreferenceField('下载', 'temp_path_enabled', '使用临时目录'),
  new PreferenceField('下载', 'temp_path', '临时目录', 'text'),
  new PreferenceField('下载', 'export_dir', '导出种子目录', 'text'),
  new PreferenceField('下载', 'export_dir_fin', '完成后导出目录', 'text'),
  new PreferenceField('下载', 'excluded_file_names_enabled', '排除文件'),
  new PreferenceField('下载', 'excluded_file_names', '排除的文件名', 'lines'),
  new PreferenceField('通知与程序', 'mail_notification_enabled', '下载完成发送邮件'),
  new PreferenceField('通知与程序', 'mail_notification_email', '邮箱', 'text'),
  new PreferenceField('通知与程序', 'mail_notification_smtp', 'SMTP 服务器', 'text'),
  new PreferenceField('通知与程序', 'mail_notification_ssl_enabled', '启用 SSL'),
  new PreferenceField('通知与程序', 'mail_notification_username', '邮件用户名', 'text'),
  new PreferenceField('通知与程序', 'mail_notification_password', '邮件密码', 'password'),
  new PreferenceField('通知与程序', 'autorun_enabled', '完成后运行程序'),
  new PreferenceField('通知与程序', 'autorun_program', '完成时执行的命令', 'text'),
  new PreferenceField('通知与程序', 'autorun_on_torrent_added_enabled', '添加后运行程序'),
  new PreferenceField('通知与程序', 'autorun_on_torrent_added_program', '添加时执行的命令', 'text'),
  new PreferenceField('连接', 'listen_port', '监听端口', 'port'),
  new PreferenceField('连接', 'upnp', 'UPnP / NAT-PMP'),
  new PreferenceField('连接', 'random_port', '启动时随机端口'),
  new PreferenceField('连接', 'max_connec', '全局最大连接数', 'unlimited'),
  new PreferenceField('连接', 'max_connec_per_torrent', '单种最大连接数', 'unlimited'),
  new PreferenceField('连接', 'max_uploads', '全局上传槽位', 'unlimited'),
  new PreferenceField('连接', 'max_uploads_per_torrent', '单种上传槽位', 'unlimited'),
  new PreferenceField('连接', 'outgoing_ports_min', '出站最小端口（0 自动）', 'optionalPort'),
  new PreferenceField('连接', 'outgoing_ports_max', '出站最大端口（0 自动）', 'optionalPort'),
  new PreferenceField('代理', 'proxy_type', '代理类型', 'choice', ['None', 'SOCKS4', 'SOCKS5', 'HTTP'], ['无', 'SOCKS4', 'SOCKS5', 'HTTP']),
  new PreferenceField('代理', 'proxy_ip', '主机地址', 'text'),
  new PreferenceField('代理', 'proxy_port', '代理端口', 'port'),
  new PreferenceField('代理', 'proxy_auth_enabled', '启用认证'),
  new PreferenceField('代理', 'proxy_username', '用户名', 'text'),
  new PreferenceField('代理', 'proxy_password', '代理密码', 'password'),
  new PreferenceField('代理', 'proxy_peer_connections', '代理 Peer 连接'),
  new PreferenceField('代理', 'proxy_hostname_lookup', '通过代理解析主机名'),
  new PreferenceField('代理', 'proxy_bittorrent', '代理 BitTorrent'),
  new PreferenceField('代理', 'proxy_rss', '代理 RSS'),
  new PreferenceField('代理', 'proxy_misc', '代理其他请求'),
  new PreferenceField('限速与计划', 'dl_limit', '下载（KiB/s，0 不限）', 'kib'),
  new PreferenceField('限速与计划', 'up_limit', '上传（KiB/s，0 不限）', 'kib'),
  new PreferenceField('限速与计划', 'alt_dl_limit', '备用下载（KiB/s）', 'kib'),
  new PreferenceField('限速与计划', 'alt_up_limit', '备用上传（KiB/s）', 'kib'),
  new PreferenceField('限速与计划', 'scheduler_enabled', '启用定时切换'),
  new PreferenceField('限速与计划', 'schedule_from_hour', '开始小时', 'hour'),
  new PreferenceField('限速与计划', 'schedule_from_min', '开始分钟', 'minute'),
  new PreferenceField('限速与计划', 'schedule_to_hour', '结束小时', 'hour'),
  new PreferenceField('限速与计划', 'schedule_to_min', '结束分钟', 'minute'),
  new PreferenceField('限速与计划', 'scheduler_days', '重复日期', 'enum', ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'], ['每天', '工作日', '周末', '周一', '周二', '周三', '周四', '周五', '周六', '周日']),
  new PreferenceField('限速与计划', 'limit_utp_rate', '限制 µTP 速度'),
  new PreferenceField('限速与计划', 'limit_tcp_overhead', '计算 TCP 开销'),
  new PreferenceField('限速与计划', 'limit_lan_peers', '限制局域网速度'),
  new PreferenceField('连接', 'dht', 'DHT'),
  new PreferenceField('连接', 'pex', 'Peer 交换'),
  new PreferenceField('连接', 'lsd', '本地用户发现'),
  new PreferenceField('连接', 'encryption', '加密方式', 'enum', ['0', '1', '2'], ['允许加密', '强制加密', '禁用加密']),
  new PreferenceField('连接', 'anonymous_mode', '匿名模式'),
  new PreferenceField('队列', 'queueing_enabled', '启用队列'),
  new PreferenceField('队列', 'max_active_downloads', '最大活跃下载数', 'unlimited'),
  new PreferenceField('队列', 'max_active_uploads', '最大活跃上传数', 'unlimited'),
  new PreferenceField('队列', 'max_active_torrents', '最大活跃种子数', 'unlimited'),
  new PreferenceField('队列', 'slow_torrent_dl_rate_threshold', '慢速下载阈值（KiB/s）', 'int'),
  new PreferenceField('队列', 'slow_torrent_ul_rate_threshold', '慢速上传阈值（KiB/s）', 'int'),
  new PreferenceField('队列', 'slow_torrent_inactive_timer', '慢速判定时间（秒）', 'int'),
  new PreferenceField('做种', 'max_ratio_enabled', '限制分享率'),
  new PreferenceField('做种', 'max_ratio', '最大分享率', 'ratio'),
  new PreferenceField('做种', 'max_seeding_time_enabled', '限制做种时间'),
  new PreferenceField('做种', 'max_seeding_time', '做种时间（分钟）', 'unlimited'),
  new PreferenceField('做种', 'max_inactive_seeding_time_enabled', '限制不活跃做种时间'),
  new PreferenceField('做种', 'max_inactive_seeding_time', '不活跃时间（分钟）', 'unlimited'),
  new PreferenceField('做种', 'max_ratio_act', '达到上限后', 'enum', ['0', '1', '2', '3'], ['停止种子', '删除种子', '删除种子和文件', '启用超级做种']),
  new PreferenceField('Tracker', 'add_trackers', '追加 Tracker 列表', 'lines'),
  new PreferenceField('Tracker', 'add_trackers_enabled', '启用追加 Tracker'),
  new PreferenceField('Tracker', 'add_trackers_url', 'Tracker 列表地址', 'text'),
  new PreferenceField('Tracker', 'add_trackers_from_url_enabled', '从 URL 追加 Tracker'),
  new PreferenceField('Tracker', 'enable_embedded_tracker', '内置 Tracker'),
  new PreferenceField('Tracker', 'embedded_tracker_port', '内置 Tracker 端口', 'port'),
  new PreferenceField('Tracker', 'embedded_tracker_port_forwarding', '内置 Tracker 端口转发'),
  new PreferenceField('RSS', 'rss_processing_enabled', '处理 RSS 订阅'),
  new PreferenceField('RSS', 'rss_refresh_interval', '刷新间隔（分钟）', 'positive'),
  new PreferenceField('RSS', 'rss_fetch_delay', '获取延迟（秒）', 'int'),
  new PreferenceField('RSS', 'rss_max_articles_per_feed', '每个源的文章上限', 'positive'),
  new PreferenceField('RSS', 'rss_auto_downloading_enabled', '自动下载'),
  new PreferenceField('RSS', 'rss_download_repack_proper_episodes', '下载 REPACK / PROPER 版本'),
  new PreferenceField('RSS', 'rss_smart_episode_filters', '智能剧集过滤器', 'lines'),
  new PreferenceField('WebUI', 'web_ui_address', '监听地址', 'text'),
  new PreferenceField('WebUI', 'web_ui_port', 'WebUI 端口', 'port'),
  new PreferenceField('WebUI', 'web_ui_upnp', 'UPnP 端口转发'),
  new PreferenceField('WebUI', 'use_https', '使用 HTTPS'),
  new PreferenceField('WebUI', 'web_ui_https_cert_path', '证书路径', 'text'),
  new PreferenceField('WebUI', 'web_ui_https_key_path', '密钥路径', 'text'),
  new PreferenceField('WebUI', 'web_ui_username', '用户名', 'required'),
  new PreferenceField('WebUI', 'bypass_local_auth', '本机免认证'),
  new PreferenceField('WebUI', 'bypass_auth_subnet_whitelist_enabled', '启用免认证子网白名单'),
  new PreferenceField('WebUI', 'bypass_auth_subnet_whitelist', '子网白名单', 'lines'),
  new PreferenceField('WebUI', 'web_ui_max_auth_fail_count', '最大认证失败次数', 'unlimited'),
  new PreferenceField('WebUI', 'web_ui_ban_duration', '封禁时长（秒）', 'int'),
  new PreferenceField('WebUI', 'web_ui_session_timeout', '会话超时（秒）', 'int'),
  new PreferenceField('WebUI', 'alternative_webui_enabled', '使用替代 WebUI'),
  new PreferenceField('WebUI', 'alternative_webui_path', '替代 WebUI 路径', 'text'),
  new PreferenceField('WebUI', 'web_ui_clickjacking_protection_enabled', '点击劫持防护'),
  new PreferenceField('WebUI', 'web_ui_csrf_protection_enabled', 'CSRF 防护'),
  new PreferenceField('WebUI', 'web_ui_secure_cookie_enabled', '安全 Cookie'),
  new PreferenceField('WebUI', 'web_ui_host_header_validation_enabled', '校验 Host 标头'),
  new PreferenceField('WebUI', 'web_ui_domain_list', '服务器域名列表', 'lines'),
  new PreferenceField('WebUI', 'web_ui_use_custom_http_headers_enabled', '自定义 HTTP 头'),
  new PreferenceField('WebUI', 'web_ui_custom_http_headers', 'HTTP 头内容', 'lines'),
  new PreferenceField('WebUI', 'web_ui_reverse_proxy_enabled', '启用反向代理'),
  new PreferenceField('WebUI', 'web_ui_reverse_proxies_list', '反向代理列表', 'lines'),
  new PreferenceField('动态 DNS', 'dyndns_enabled', '动态 DNS'),
  new PreferenceField('动态 DNS', 'dyndns_service', '服务商', 'enum', ['0', '1'], ['DynDNS', 'No-IP']),
  new PreferenceField('动态 DNS', 'dyndns_domain', '域名', 'text'),
  new PreferenceField('动态 DNS', 'dyndns_username', '用户名', 'text'),
  new PreferenceField('动态 DNS', 'dyndns_password', '动态 DNS 密码', 'password'),
  new PreferenceField('高级', 'resume_data_storage_type', '恢复数据存储', 'choice', ['Legacy', 'SQLite'], ['传统模式', 'SQLite']),
  new PreferenceField('高级', 'torrent_content_remove_option', '文件删除方式', 'choice', ['Delete', 'MoveToTrash'], ['删除', '移动到回收站']),
  new PreferenceField('高级', 'memory_working_set_limit', '内存上限（MiB）', 'int'),
  new PreferenceField('高级', 'save_resume_data_interval', '保存恢复数据间隔（分钟）', 'int'),
  new PreferenceField('高级', 'save_statistics_interval', '保存统计间隔（分钟）', 'int'),
  new PreferenceField('高级', 'torrent_file_size_limit', '种子文件上限（MiB）', 'mib'),
  new PreferenceField('高级', 'resolve_peer_countries', '解析 Peer 所在地'),
  new PreferenceField('高级', 'reannounce_when_address_changed', '地址变化后重新汇报'),
  new PreferenceField('高级', 'ignore_ssl_errors', '忽略 SSL 错误'),
  new PreferenceField('高级', 'python_executable_path', 'Python 可执行文件路径', 'text'),
  new PreferenceField('高级', 'app_instance_name', '实例名称', 'text'),
  new PreferenceField('高级', 'refresh_interval', '刷新间隔（毫秒）', 'int'),
  new PreferenceField('高级', 'bdecode_depth_limit', 'Bencode 深度上限', 'positive'),
  new PreferenceField('高级', 'bdecode_token_limit', 'Bencode 标记上限', 'positive'),
  new PreferenceField('磁盘与缓存', 'async_io_threads', '异步 I/O 线程', 'positive'),
  new PreferenceField('磁盘与缓存', 'hashing_threads', '哈希线程', 'positive'),
  new PreferenceField('磁盘与缓存', 'file_pool_size', '文件池大小', 'positive'),
  new PreferenceField('磁盘与缓存', 'checking_memory_use', '校验内存（MiB）', 'positive'),
  new PreferenceField('磁盘与缓存', 'disk_queue_size', '磁盘队列大小（KiB）', 'kib'),
  new PreferenceField('磁盘与缓存', 'disk_io_type', '磁盘 I/O 类型', 'enum', ['0', '1'], ['默认', 'mmap']),
  new PreferenceField('磁盘与缓存', 'disk_io_read_mode', '读取缓存', 'enum', ['0', '1'], ['禁用系统缓存', '启用系统缓存']),
  new PreferenceField('磁盘与缓存', 'disk_io_write_mode', '写入缓存', 'enum', ['0', '1'], ['禁用系统缓存', '启用系统缓存']),
  new PreferenceField('磁盘与缓存', 'enable_coalesce_read_write', '合并读写'),
  new PreferenceField('磁盘与缓存', 'enable_upload_suggestions', '发送分块上传建议'),
  new PreferenceField('磁盘与缓存', 'send_buffer_watermark', '发送缓冲水位（KiB）', 'int'),
  new PreferenceField('磁盘与缓存', 'send_buffer_low_watermark', '发送缓冲低水位（KiB）', 'int'),
  new PreferenceField('磁盘与缓存', 'send_buffer_watermark_factor', '发送缓冲水位系数（%）', 'int'),
  new PreferenceField('高级网络', 'connection_speed', '每秒连接数', 'int'),
  new PreferenceField('高级网络', 'socket_send_buffer_size', 'Socket 发送缓冲', 'int'),
  new PreferenceField('高级网络', 'socket_receive_buffer_size', 'Socket 接收缓冲', 'int'),
  new PreferenceField('高级网络', 'socket_backlog_size', 'Socket 等待队列', 'int'),
  new PreferenceField('高级网络', 'upnp_lease_duration', 'UPnP 租期（秒）', 'int'),
  new PreferenceField('高级网络', 'peer_tos', 'Peer TOS', 'byte'),
  new PreferenceField('高级网络', 'utp_tcp_mixed_mode', 'µTP 与 TCP 混合策略', 'enum', ['0', '1'], ['优先 TCP', '按比例分配']),
  new PreferenceField('高级网络', 'idn_support_enabled', '支持国际化域名'),
  new PreferenceField('高级网络', 'enable_multi_connections_from_same_ip', '允许同一 IP 多连接'),
  new PreferenceField('高级网络', 'validate_https_tracker_certificate', '校验 HTTPS Tracker 证书'),
  new PreferenceField('高级网络', 'ssrf_mitigation', 'SSRF 防护'),
  new PreferenceField('高级网络', 'block_peers_on_privileged_ports', '阻止特权端口 Peer'),
  new PreferenceField('高级网络', 'upload_choking_algorithm', '上传阻塞算法', 'enum', ['0', '1'], ['固定槽位', '按速率']),
  new PreferenceField('高级网络', 'upload_slots_behavior', '上传槽位策略', 'enum', ['0', '1', '2'], ['轮询', '最快上传', '防止阻塞']),
  new PreferenceField('Tracker', 'announce_to_all_trackers', '向同组全部 Tracker 汇报'),
  new PreferenceField('Tracker', 'announce_to_all_tiers', '向所有分组汇报'),
  new PreferenceField('Tracker', 'announce_ip', '汇报 IP 地址', 'text'),
  new PreferenceField('Tracker', 'announce_port', '汇报端口（0 自动）', 'optionalPort'),
  new PreferenceField('Tracker', 'max_concurrent_http_announces', '最大并发 HTTP 汇报数', 'positive'),
  new PreferenceField('Tracker', 'stop_tracker_timeout', '停止汇报超时（秒）', 'int'),
  new PreferenceField('高级网络', 'peer_turnover', 'Peer 更替比例（%）', 'percent'),
  new PreferenceField('高级网络', 'peer_turnover_cutoff', 'Peer 更替阈值（%）', 'percent'),
  new PreferenceField('高级网络', 'peer_turnover_interval', 'Peer 更替间隔（秒）', 'int'),
  new PreferenceField('高级网络', 'request_queue_size', '每个 Peer 最大请求数', 'positive'),
  new PreferenceField('高级网络', 'dht_bootstrap_nodes', 'DHT 引导节点', 'lines'),
  new PreferenceField('I2P', 'i2p_enabled', '启用 I2P'),
  new PreferenceField('I2P', 'i2p_address', '地址', 'text'),
  new PreferenceField('I2P', 'i2p_port', '端口', 'port'),
  new PreferenceField('I2P', 'i2p_inbound_quantity', '入站隧道数', 'int'),
  new PreferenceField('I2P', 'i2p_outbound_quantity', '出站隧道数', 'int'),
  new PreferenceField('I2P', 'i2p_inbound_length', '入站长度', 'int'),
  new PreferenceField('I2P', 'i2p_outbound_length', '出站长度', 'int'),
  new PreferenceField('I2P', 'i2p_mixed_mode', '混合模式'),
];

export const TR_FIELDS: PreferenceField[] = [
  new PreferenceField('存储', 'download-dir', '下载目录', 'required'),
  new PreferenceField('存储', 'incomplete-dir', '未完成文件目录', 'text'),
  new PreferenceField('存储', 'incomplete-dir-enabled', '使用未完成目录'),
  new PreferenceField('存储', 'rename-partial-files', '为未完成文件添加扩展名'),
  new PreferenceField('限速与计划', 'speed-limit-down', '下载上限（kB/s）', 'int'),
  new PreferenceField('限速与计划', 'speed-limit-up', '上传上限（kB/s）', 'int'),
  new PreferenceField('限速与计划', 'speed-limit-down-enabled', '启用下载限速'),
  new PreferenceField('限速与计划', 'speed-limit-up-enabled', '启用上传限速'),
  new PreferenceField('限速与计划', 'alt-speed-down', '备用下载（kB/s）', 'int'),
  new PreferenceField('限速与计划', 'alt-speed-up', '备用上传（kB/s）', 'int'),
  new PreferenceField('限速与计划', 'alt-speed-enabled', '开启备用限速'),
  new PreferenceField('限速与计划', 'alt-speed-time-enabled', '启用定时切换'),
  new PreferenceField('限速与计划', 'alt-speed-time-begin', '开始时间', 'time'),
  new PreferenceField('限速与计划', 'alt-speed-time-end', '结束时间', 'time'),
  new PreferenceField('限速与计划', 'alt-speed-time-day', '重复日期', 'days'),
  new PreferenceField('网络', 'peer-limit-global', '全局 Peer 上限', 'positive'),
  new PreferenceField('网络', 'peer-limit-per-torrent', '单种 Peer 上限', 'positive'),
  new PreferenceField('网络', 'peer-port', '监听端口', 'port'),
  new PreferenceField('网络', 'port-forwarding-enabled', '端口转发'),
  new PreferenceField('网络', 'peer-port-random-on-start', '启动时随机端口'),
  new PreferenceField('网络', 'tcp-enabled', '启用 TCP'),
  new PreferenceField('队列', 'download-queue-enabled', '启用下载队列'),
  new PreferenceField('队列', 'download-queue-size', '下载队列长度', 'positive'),
  new PreferenceField('队列', 'seed-queue-enabled', '启用做种队列'),
  new PreferenceField('队列', 'seed-queue-size', '做种队列长度', 'positive'),
  new PreferenceField('队列', 'queue-stalled-enabled', '判定停滞种子'),
  new PreferenceField('队列', 'queue-stalled-minutes', '停滞时间（分钟）', 'positive'),
  new PreferenceField('做种', 'seedRatioLimited', '限制分享率'),
  new PreferenceField('做种', 'seedRatioLimit', '分享率上限', 'ratio'),
  new PreferenceField('做种', 'idle-seeding-limit-enabled', '空闲后停止做种'),
  new PreferenceField('做种', 'idle-seeding-limit', '空闲时间（分钟）', 'positive'),
  new PreferenceField('网络', 'dht-enabled', 'DHT'),
  new PreferenceField('网络', 'pex-enabled', 'Peer 交换'),
  new PreferenceField('网络', 'lpd-enabled', '本地用户发现'),
  new PreferenceField('网络', 'utp-enabled', 'µTP'),
  new PreferenceField('网络', 'encryption', '加密方式', 'choice', ['tolerated', 'preferred', 'required'], ['允许明文', '优先加密', '强制加密']),
  new PreferenceField('网络', 'blocklist-enabled', '启用屏蔽列表'),
  new PreferenceField('网络', 'blocklist-url', '屏蔽列表地址', 'text'),
  new PreferenceField('其他', 'start-added-torrents', '添加后启动'),
  new PreferenceField('其他', 'trash-original-torrent-files', '移除原种子文件'),
  new PreferenceField('其他', 'cache-size-mb', '缓存大小（MiB）', 'int'),
];

export class DownloaderPreferences {
  fields: PreferenceField[] = [];
  groups: string[] = [];
  private original: Map<string, string> = new Map();
  private draft: Map<string, string> = new Map();

  constructor(raw: JsonMap, transmission: boolean) {
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) throw new Error('下载器未返回偏好设置');
    const schema = transmission ? TR_FIELDS : QB_FIELDS;
    for (const field of schema) {
      const alias = field.key.replace(/-/g, '_').replace(/[A-Z]/g, (letter: string) => '_' + letter.toLowerCase());
      const value = raw[field.key] ?? raw[alias];
      if (value === undefined || value === null || typeof value === 'object') continue;
      this.fields.push(field);
      this.original.set(field.key, field.display(value));
    }
    this.groups = Array.from(new Set<string>(this.fields.map(f => f.group)));
    if (!this.groups.length) throw new Error('下载器没有返回支持的偏好字段');
  }

  get(key: string): string {
    return this.draft.get(key) ?? this.original.get(key) ?? '';
  }

  change(key: string, value: string): void {
    if (!this.original.has(key)) return;
    if (this.original.get(key) === value) this.draft.delete(key);
    else this.draft.set(key, value);
  }

  get count(): number { return this.draft.size; }

  day(day: number): boolean {
    return (Number(this.get('alt-speed-time-day')) & (1 << day)) !== 0;
  }

  toggleDay(day: number): void {
    if (day < 0 || day > 6) return;
    const key = 'alt-speed-time-day';
    this.change(key, String(Number(this.get(key)) ^ (1 << day)));
  }

  payload(): JsonMap {
    const body: JsonMap = {};
    for (const field of this.fields) {
      const key = field.key;
      if (!this.draft.has(key)) continue;
      const value = this.get(key);
      if (field.kind === 'password' && !value.trim()) continue;
      const encoded = field.encode(value);
      if (field.kind !== 'password' && field.display(encoded) === this.original.get(key)) continue;
      body[key] = encoded;
    }
    const min = Number(this.get('outgoing_ports_min'));
    const max = Number(this.get('outgoing_ports_max'));
    if ((this.draft.has('outgoing_ports_min') || this.draft.has('outgoing_ports_max')) &&
      ((min === 0) !== (max === 0) || min > max)) {
      throw new Error('出站端口须同时为 0，或最小端口不大于最大端口');
    }
    if (this.get('alt-speed-time-enabled') === 'true' &&
      Object.keys(body).some(key => key.startsWith('alt-speed-time-'))) {
      if (!Number(this.get('alt-speed-time-day'))) throw new Error('定时切换至少选择一天');
      if (this.get('alt-speed-time-begin') === this.get('alt-speed-time-end')) throw new Error('开始和结束时间不能相同');
    }
    this.checkDependency(body, 'temp_path_enabled', 'temp_path', '请填写临时目录');
    this.checkDependency(body, 'incomplete-dir-enabled', 'incomplete-dir', '请填写未完成文件目录');
    this.checkDependency(body, 'blocklist-enabled', 'blocklist-url', '请填写屏蔽列表地址');
    this.checkDependency(body, 'alternative_webui_enabled', 'alternative_webui_path', '请填写替代 WebUI 路径');
    if ((body['proxy_type'] !== undefined || body['proxy_ip'] !== undefined) &&
      this.get('proxy_type') !== 'None' && !this.get('proxy_ip').trim()) throw new Error('请填写代理主机地址');
    return body;
  }

  private checkDependency(body: JsonMap, flag: string, key: string, message: string): void {
    if ((body[flag] !== undefined || body[key] !== undefined) && this.get(flag) === 'true' &&
      !this.get(key).trim()) throw new Error(message);
  }
}
