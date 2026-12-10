// Settings 对话框（M2.5 体验打磨，New UI 观感）。
//
// 两项真生效：编辑器字号通过 editorFontSizeProvider 即时驱动编辑器；主题 Dark/Light
// 通过 themeModeProvider 即时驱动 MaterialApp.themeMode。设置不写盘，重启回落默认。
// 入口见左侧工具窗口条底部的设置齿轮。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:freeidea/app/settings.dart';
import 'package:freeidea/app/theme.dart';

Future<void> showSettingsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const SettingsDialog(),
  );
}

class SettingsDialog extends ConsumerWidget {
  const SettingsDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontSize = ref.watch(editorFontSizeProvider);
    final ide = context.ide;
    return Dialog(
      backgroundColor: ide.header,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(IdeSpacing.tabRadius),
        side: BorderSide(color: ide.border),
      ),
      child: SizedBox(
        width: 440,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'Settings',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: ide.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close, size: 18, color: ide.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Divider(color: ide.borderSubtle, height: 1),
              const SizedBox(height: 14),
              const _SectionHeader('Editor'),
              _SettingRow(
                label: 'Font size',
                hint: '${fontSize.round()} px',
                trailing: _Stepper(
                  value: fontSize.round(),
                  onChanged: (delta) {
                    final next = (fontSize + delta).clamp(
                        kEditorFontSizeMin, kEditorFontSizeMax);
                    ref.read(editorFontSizeProvider.notifier).state = next;
                  },
                ),
              ),
              const SizedBox(height: 16),
              const _SectionHeader('Appearance'),
              _SettingRow(
                label: 'Theme',
                hint: 'Dark / Light 即时切换（不写盘）',
                trailing: const _ThemeMenu(),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 0.6,
            fontWeight: FontWeight.w600,
            color: context.ide.textMuted,
          ),
        ),
      );
}

class _SettingRow extends StatelessWidget {
  final String label;
  final String hint;
  final Widget trailing;
  const _SettingRow({
    required this.label,
    required this.hint,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final ide = context.ide;
    return Row(
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 13, color: ide.textPrimary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            hint,
            style: TextStyle(fontSize: 11, color: ide.textMuted),
          ),
        ),
        trailing,
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  final int value;
  final ValueChanged<double> onChanged;
  const _Stepper({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final ide = context.ide;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _stepButton(Icons.remove, () => onChanged(-1), ide),
        SizedBox(
          width: 44,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: ide.textPrimary),
          ),
        ),
        _stepButton(Icons.add, () => onChanged(1), ide),
      ],
    );
  }

  Widget _stepButton(IconData icon, VoidCallback onTap, IdePalette ide) =>
      IconButton(
        onPressed: onTap,
        tooltip: icon == Icons.remove ? 'Decrease' : 'Increase',
        iconSize: 18,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        icon: Icon(icon, color: ide.textSecondary),
      );
}

/// 主题下拉：Dark / Light 均可选，当前项打勾；选中即写 themeModeProvider。
class _ThemeMenu extends ConsumerWidget {
  const _ThemeMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ide = context.ide;
    final mode = ref.watch(themeModeProvider);
    final isLight = mode == ThemeMode.light;
    final currentLabel = isLight ? 'Light' : 'Dark (New UI)';
    return PopupMenuButton<String>(
      tooltip: 'Theme',
      offset: const Offset(0, -8),
      onSelected: (v) {
        ref.read(themeModeProvider.notifier).state =
            v == 'light' ? ThemeMode.light : ThemeMode.dark;
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: 'dark',
          child: Row(
            children: [
              SizedBox(
                width: 18,
                child: !isLight
                    ? Icon(Icons.check, size: 14, color: ide.accent)
                    : null,
              ),
              const Text('Dark (New UI)'),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'light',
          child: Row(
            children: [
              SizedBox(
                width: 18,
                child: isLight
                    ? Icon(Icons.check, size: 14, color: ide.accent)
                    : null,
              ),
              const Text('Light'),
            ],
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: ide.controls,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: ide.borderSubtle),
        ),
        child: Text(
          currentLabel,
          style: TextStyle(fontSize: 12, color: ide.textPrimary),
        ),
      ),
    );
  }
}
