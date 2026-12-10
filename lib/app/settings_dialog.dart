// Settings 对话框（M2.5 体验打磨，New UI 观感）。
//
// 当前为“交互壳 + 一项真生效”：编辑器字号通过 editorFontSizeProvider 即时驱动编辑器；
// 主题切换仅列出 Dark（Light 位置保留、置灰待后续 light token 落地）。设置不写盘，
// 重启回落默认。入口见左侧工具窗口条底部的设置齿轮。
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
    return Dialog(
      backgroundColor: IdeColors.header,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(IdeSpacing.tabRadius),
        side: const BorderSide(color: IdeColors.border),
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
                  const Text(
                    'Settings',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: IdeColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close,
                        size: 18, color: IdeColors.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Divider(color: IdeColors.borderSubtle, height: 1),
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
                hint: 'Light 主题即将推出',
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
          style: const TextStyle(
            fontSize: 11,
            letterSpacing: 0.6,
            fontWeight: FontWeight.w600,
            color: IdeColors.textMuted,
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
  Widget build(BuildContext context) => Row(
        children: [
          Text(
            label,
            style: const TextStyle(
                fontSize: 13, color: IdeColors.textPrimary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              hint,
              style:
                  const TextStyle(fontSize: 11, color: IdeColors.textMuted),
            ),
          ),
          trailing,
        ],
      );
}

class _Stepper extends StatelessWidget {
  final int value;
  final ValueChanged<double> onChanged;
  const _Stepper({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _stepButton(Icons.remove, () => onChanged(-1)),
        SizedBox(
          width: 44,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 13, color: IdeColors.textPrimary),
          ),
        ),
        _stepButton(Icons.add, () => onChanged(1)),
      ],
    );
  }

  Widget _stepButton(IconData icon, VoidCallback onTap) => IconButton(
        onPressed: onTap,
        tooltip: icon == Icons.remove ? 'Decrease' : 'Increase',
        iconSize: 18,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        icon: Icon(icon, color: IdeColors.textSecondary),
      );
}

/// 主题下拉：仅 Dark 可选，Light 置灰保留位置（待 light token）。
class _ThemeMenu extends StatelessWidget {
  const _ThemeMenu();

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Theme',
      enabled: true,
      offset: const Offset(0, -8),
      onSelected: (_) {},
      itemBuilder: (context) => const [
        PopupMenuItem<String>(
          value: 'dark',
          child: Row(
            children: [
              SizedBox(
                width: 18,
                child: Icon(Icons.check,
                    size: 14, color: IdeColors.accent),
              ),
              Text('Dark (New UI)'),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'light',
          enabled: false,
          child: Text('Light'),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: IdeColors.controls,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: IdeColors.borderSubtle),
        ),
        child: const Text(
          'Dark (New UI)',
          style: TextStyle(fontSize: 12, color: IdeColors.textPrimary),
        ),
      ),
    );
  }
}
