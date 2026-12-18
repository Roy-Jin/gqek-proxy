import 'package:flutter/widgets.dart';

import '../../../../core/ui/design/design.dart';

/// 后台详情页的分区弹窗。
///
/// 默认（[pinned] 为 false）外层滚动负责整张弹窗内容，分区内容自身不嵌套滚动、
/// 不锁定高度，适合静态分区（基本信息、审核轨迹、完结报告）。
///
/// 列表类分区（报名列表、成绩管理、已删除成员）传 [pinned] 为 true：标题与分区
/// 顶部的搜索/切换固定在弹窗内，列表自身在剩余高度内滚动，不再随整张弹窗一起
/// 滚动，也无需手动点击「加载更多」。
class AdminSectionSheet extends StatelessWidget {
  const AdminSectionSheet({
    super.key,
    required this.title,
    required this.child,
    this.pinned = false,
  });

  final String title;
  final Widget child;
  final bool pinned;

  @override
  Widget build(BuildContext context) {
    // The header (top padding, grabber, title) is built once and shared by the
    // pinned and scrolling branches, so the drag handle can never drift to the
    // sheet edge in one mode only.
    final Widget header = Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const AppSheetGrabber(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
      ),
    );

    if (!pinned) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              header,
              child,
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            header,
            Flexible(child: child),
          ],
        ),
      ),
    );
  }
}
