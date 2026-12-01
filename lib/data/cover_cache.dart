import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../core/system_proxy.dart';

/// 番剧封面专用缓存：和网页登录共用同一套系统代理。
///
/// 代理设置变化后调用 [resetRankumiCacheManager]，让新的封面请求
/// 用新代理重建底层 HTTP client。
CacheManager? _instance;

CacheManager get rankumiCacheManager => _instance ??= _createCacheManager();

void resetRankumiCacheManager() {
  _instance = null;
}

CacheManager _createCacheManager() => CacheManager(
  Config(
    'rankumiCovers',
    stalePeriod: const Duration(days: 30),
    maxNrOfCacheObjects: 500,
    fileService: HttpFileService(httpClient: SystemProxy.createClient()),
  ),
);
