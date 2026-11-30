import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../core/system_proxy.dart';

/// 番剧封面专用缓存：和网页登录共用同一套系统代理。
final CacheManager rankumiCacheManager = CacheManager(
  Config(
    'rankumiCovers',
    stalePeriod: const Duration(days: 30),
    maxNrOfCacheObjects: 500,
    fileService: HttpFileService(httpClient: SystemProxy.createClient()),
  ),
);
