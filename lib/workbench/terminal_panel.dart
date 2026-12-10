// 集成终端面板宿主（M3 收尾：多终端 Tab）。
//
// 结构：工具窗口头部（会话 Tab 栏 + 新建「+」+ 折叠「✕」）+ 当前激活会话的 TerminalView。
// 会话本体（PTY / xterm 模型 / 输出订阅）在 [terminalSessionsProvider] 里，故切 Tab /
// 折叠面板都不销毁 shell、后台输出继续累积；仅关闭 Tab 或退出应用才 kill。
//
// 首帧后若还没有任何会话，自动开一个（对齐 IDEA 默认带一个终端）。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:xterm/xterm.dart';

import 'package:freeidea/app/theme.dart';
import 'package:freeidea/workbench/terminal_sessions.dart';

class TerminalPanelHost extends ConsumerStatefulWidget {
  const TerminalPanelHost({super.key, required this.onCollapse});

  /// 折叠整个终端面板（idea_shell 置 _showTerminal=false）。
  final VoidCallback onCollapse;

  @override
  ConsumerState<TerminalPanelHost> createState() => _TerminalPanelHostState();
}

class _TerminalPanelHostState extends ConsumerState<TerminalPanelHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(terminalSessionsProvider).isEmpty) {
        ref.read(terminalSessionsProvider.notifier).newSession();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ide = context.ide;
    final st = ref.watch(terminalSessionsProvider);
    final notifier = ref.read(terminalSessionsProvider.notifier);

    return Column(
      children: [
        Container(
          height: IdeSpacing.toolWindowHeaderHeight,
          decoration: BoxDecoration(
            color: ide.header,
            border: Border(
              top: BorderSide(color: ide.borderSubtle),
              bottom: BorderSide(color: ide.borderSubtle),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              for (final s in st.sessions)
                _SessionTab(
                  label: s.title,
                  selected: s.key == st.activeKey,
                  onTap: () => notifier.setActive(s.key),
                  onClose: () => notifier.closeSession(s.key),
                ),
              InkWell(
                onTap: notifier.newSession,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Icon(Icons.add, size: 15, color: ide.textMuted),
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: widget.onCollapse,
                child: Icon(Icons.close, size: 15, color: ide.textMuted),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            color: ide.background,
            child: st.active == null
                ? Center(
                    child: Text(
                      'No terminal. Click + to start one.',
                      style: TextStyle(fontSize: 12, color: ide.textSecondary),
                    ),
                  )
                // 只渲染当前激活会话；后台会话的 PTY / 输出累积由 provider
                // 里的模型维持（订阅不依赖视图），切回时重挂视图即见完整缓冲。
                : TerminalTabView(
                    key: ValueKey(st.active!.key),
                    session: st.active!,
                    focused: true,
                  ),
          ),
        ),
      ],
    );
  }
}

/// 单个会话的渲染视图：把 [TerminalSession.model] 接到 [TerminalView]。
/// 用 ValueKey(session.key) 绑定，切 Tab 时视图重挂，但模型（在 provider 里）不丢。
class TerminalTabView extends StatelessWidget {
  const TerminalTabView({
    super.key,
    required this.session,
    required this.focused,
  });

  final TerminalSession session;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    return TerminalView(
      session.model,
      autofocus: focused,
      theme: _terminalTheme(context.ide),
      // 主字体 JetBrainsMono（与编辑器一致），CJK 回退到内嵌 WenQuanYi Micro Hei，
      // 覆盖 xterm 默认回退表（那表里的系统 CJK 字体本机并未安装 → 中文豆腐块）。
      textStyle: TerminalStyle(
        fontFamily: IdeFonts.editor,
        fontFamilyFallback: <String>[...IdeFonts.cjkFallback, 'monospace'],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    );
  }
}

/// 头部会话 Tab（New UI：小写文案 + 选中强调下划线 + 悬停可见的关闭 ✕）。
class _SessionTab extends StatelessWidget {
  const _SessionTab({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.onClose,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final ide = context.ide;
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: selected ? ide.textPrimary : ide.textSecondary,
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: onClose,
                  child: Icon(Icons.close, size: 12, color: ide.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Container(
              height: 2,
              width: 40,
              color: selected ? ide.accent : Colors.transparent,
            ),
          ],
        ),
      ),
    );
  }
}

/// 用 ide 调色板搭终端主题（背景/前景/光标/选区跟随 light/dark），
/// 16 色 ANSI 沿用 xterm 内置暗色调色板（避免在组件里写 Color 字面量）。
TerminalTheme _terminalTheme(IdePalette ide) {
  const base = TerminalThemes.defaultTheme;
  return TerminalTheme(
    cursor: ide.accent,
    selection: ide.selection,
    foreground: ide.textPrimary,
    background: ide.background,
    black: base.black,
    red: base.red,
    green: base.green,
    yellow: base.yellow,
    blue: base.blue,
    magenta: base.magenta,
    cyan: base.cyan,
    white: base.white,
    brightBlack: base.brightBlack,
    brightRed: base.brightRed,
    brightGreen: base.brightGreen,
    brightYellow: base.brightYellow,
    brightBlue: base.brightBlue,
    brightMagenta: base.brightMagenta,
    brightCyan: base.brightCyan,
    brightWhite: base.brightWhite,
    searchHitBackground: base.searchHitBackground,
    searchHitBackgroundCurrent: base.searchHitBackgroundCurrent,
    searchHitForeground: base.searchHitForeground,
  );
}
