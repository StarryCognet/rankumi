import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/state/app_state.dart';

void main() {
  test('Bangumi 首页切换筛选后旧收藏响应不能提交', () async {
    final requests = RequestEpoch();
    final oldResponse = Completer<String>();
    final currentResponse = Completer<String>();
    String? visible;

    final oldRequestId = requests.next();
    final oldRequest = oldResponse.future.then((value) {
      if (requests.isCurrent(oldRequestId)) visible = value;
    });
    final currentRequestId = requests.next();
    final currentRequest = currentResponse.future.then((value) {
      if (requests.isCurrent(currentRequestId)) visible = value;
    });

    currentResponse.complete('当前状态');
    await currentRequest;
    oldResponse.complete('旧状态');
    await oldRequest;

    expect(visible, '当前状态');
  });

  test('选番搜索关键词变化后旧 Bangumi 响应不能提交', () async {
    final requests = RequestEpoch();
    final oldResponse = Completer<String>();
    String? visible;

    final oldRequestId = requests.next();
    final oldRequest = oldResponse.future.then((value) {
      if (requests.isCurrent(oldRequestId)) visible = value;
    });
    requests.invalidate();

    oldResponse.complete('旧关键词结果');
    await oldRequest;

    expect(visible, isNull);
  });
}
