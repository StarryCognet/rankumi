import 'package:flutter/material.dart' as material;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

void main() {
  testWidgets('底部栏出现/移除时 body 不重建，滚动位置保持', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var showFoot = false;
    late StateSetter setHostState;

    await tester.pumpWidget(
      material.MaterialApp(
        theme: material.ThemeData(
          colorScheme: material.ColorScheme.fromSeed(
            seedColor: const Color(0xFFFF7A59),
          ),
        ),
        home: ViewScope(
          size: const Size(900, 700),
          isMobile: false,
          child: StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              return PrismScaffold(
                bar: PreferredSize(
                  preferredSize: const Size.fromHeight(pageToolbarHeight),
                  child: const AppBar(title: Text('测试')),
                ),
                // 选番页就是靠这个 null → 非 null 的切换显示「已选」栏。
                foot: showFoot ? const SizedBox(height: 56) : null,
                footInset: showFoot ? 56 : 0,
                body: ListView.builder(
                  controller: controller,
                  itemExtent: 40,
                  itemCount: 100,
                  itemBuilder: (_, index) =>
                      SizedBox(height: 40, child: Text('第 $index 行')),
                ),
              );
            },
          ),
        ),
      ),
    );

    controller.jumpTo(1200);
    await tester.pump();
    expect(controller.offset, moreOrLessEquals(1200));

    setHostState(() => showFoot = true);
    await tester.pumpAndSettle();
    expect(controller.offset, moreOrLessEquals(1200));

    setHostState(() => showFoot = false);
    await tester.pumpAndSettle();
    expect(controller.offset, moreOrLessEquals(1200));
  });
}
