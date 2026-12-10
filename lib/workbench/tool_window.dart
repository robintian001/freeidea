// 通用工具窗口容器：顶部固定 header（title + subtitle + 关闭/折叠），下方 body。
//
// 目前 Project / Terminal 使用。未来 Run/Debug、VCS、Structure 复用同一壳。
import 'package:flutter/material.dart';

import 'package:freeidea/app/theme.dart';

class ToolWindow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final VoidCallback? onClose;

  const ToolWindow({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: IdeSpacing.toolWindowHeaderHeight,
          decoration: const BoxDecoration(
            color: IdeColors.header,
            border: Border(bottom: BorderSide(color: IdeColors.borderSubtle)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: IdeColors.textPrimary,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    subtitle!,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: IdeColors.textMuted,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              if (onClose != null)
                InkWell(
                  onTap: onClose,
                  child: const Icon(Icons.close,
                      size: 15, color: IdeColors.textMuted),
                ),
            ],
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}
