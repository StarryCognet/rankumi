/// 应用级常量：名称、数据源地址、请求标识。
library;

const String kAppName = 'Rankumi';
const String kAppChineseName = '番谱';
const String kAppFullName = 'Rankumi · 番谱';
const String kSlogan = '看过的番，终有一谱。';
const String kAppVersion = '0.6.1';

/// Bangumi 要求可识别的 User-Agent，否则部分接口会直接拒绝。
const String kUserAgent =
    'Rankumi/0.1 (Flutter; Windows/Android; +https://github.com/StarryCognet/rankumi)';

const String kBangumiApiBase = 'https://api.bgm.tv';
const String kBangumiOAuthAuthorize = 'https://bgm.tv/oauth/authorize';
const String kBangumiOAuthToken = 'https://bgm.tv/oauth/access_token';
const String kBangumiAppRegisterUrl = 'https://bgm.tv/dev/app';

/// 个人令牌页：不需要注册 OAuth 应用，登录新站后可直接创建。
const String kBangumiTokenPageUrl = 'https://next.bgm.tv/demo/access-token';

/// 官方关于个人令牌的说明帖。
const String kBangumiTokenHowToUrl = 'https://bgm.tv/group/topic/370315';

const String kBilibiliApiBase = 'https://api.bilibili.com';
const String kBilibiliReferer = 'https://www.bilibili.com/';

/// 桌面 OAuth 回环端口，需与 Bangumi 应用后台填写的回调地址一致。
const int kDesktopOAuthPort = 53682;

/// Android WebView 拦截用回调地址（不需要真实可访问，只要与应用后台一致）。
const String kMobileOAuthRedirect = 'https://rankumi.app/oauth/callback';

/// 动画条目在 Bangumi 中的 subject_type。
const int kBangumiAnimeType = 2;

/// 中文渲染回退字体（导出 PNG 时也使用）。
const List<String> kCjkFallback = [
  'Microsoft YaHei',
  'PingFang SC',
  'Noto Sans CJK SC',
  'Noto Sans SC',
  'Source Han Sans SC',
  'sans-serif',
];

/// Bangumi 收藏状态：1 想看，2 看过，3 在看，4 搁置，5 抛弃。
const Map<int, String> kBangumiCollectionTypes = {
  1: '想看',
  2: '看过',
  3: '在看',
  4: '搁置',
  5: '抛弃',
};
