/// 全应用共用两档断点，避免每个页面各用一套数字导致窗口拖动时布局乱跳。
///
/// - `< kCompactBreakpoint`：手机/窄窗口，底部 Dock、底部 sheet、紧凑卡片。
/// - `>= kExpandedBreakpoint`：宽屏，左侧栏 + 桌面布局。
/// - 中间是平板宽度，沿用紧凑导航但用桌面尺寸的内容。
const double kCompactBreakpoint = 700;
const double kExpandedBreakpoint = 920;

bool isCompactWidth(double width) => width < kCompactBreakpoint;

bool isExpandedWidth(double width) => width >= kExpandedBreakpoint;
