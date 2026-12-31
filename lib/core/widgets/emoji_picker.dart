import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Tabbed emoji grid shared by the notebook and the AI chat.
class EmojiPicker extends StatelessWidget {
  final ValueChanged<String> onPick;
  final double height;

  const EmojiPicker({super.key, required this.onPick, this.height = 240});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DefaultTabController(
      length: _emojiGroups.length,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: palette.isDark ? palette.text : AppColors.primary,
            unselectedLabelColor: palette.muted,
            indicatorColor: AppColors.primary,
            tabs: [for (final g in _emojiGroups.keys) Tab(text: g)],
          ),
          SizedBox(
            height: height,
            child: TabBarView(
              children: [
                for (final group in _emojiGroups.values)
                  GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 52,
                          mainAxisSpacing: 4,
                          crossAxisSpacing: 4,
                        ),
                    itemCount: group.length,
                    itemBuilder: (_, i) => InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => onPick(group[i]),
                      child: Center(
                        child: Text(
                          group[i],
                          style: const TextStyle(fontSize: 28),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _emojiGroups = <String, List<String>>{
  'Smileys': [
    '😀',
    '😃',
    '😄',
    '😁',
    '😊',
    '🙂',
    '😉',
    '😍',
    '🥰',
    '😘',
    '😎',
    '🤩',
    '🥳',
    '🤔',
    '🤗',
    '😴',
    '😢',
    '😭',
    '😡',
    '😱',
    '😅',
    '😇',
    '🙃',
    '😌',
  ],
  'Learning': [
    '📚',
    '📖',
    '📝',
    '✏️',
    '🖊️',
    '📓',
    '🎒',
    '🏫',
    '🎓',
    '🧮',
    '🔬',
    '🧪',
    '🔭',
    '📐',
    '📏',
    '💡',
    '🧠',
    '💻',
    '📊',
    '🏆',
    '🎯',
    '📌',
    '📎',
    '📅',
  ],
  'Nature': [
    '🌍',
    '🌎',
    '🌏',
    '☀️',
    '🌙',
    '⭐',
    '🌈',
    '☁️',
    '🌧️',
    '❄️',
    '🔥',
    '💧',
    '🌱',
    '🌳',
    '🌸',
    '🌺',
    '🐘',
    '🦁',
    '🦒',
    '🐦',
    '🐟',
    '🦋',
    '🪐',
    '🚀',
  ],
  'Symbols': [
    '❤️',
    '🧡',
    '💛',
    '💚',
    '💙',
    '💜',
    '🖤',
    '🤍',
    '✅',
    '❌',
    '⚠️',
    '❗',
    '❓',
    '⏰',
    '🔔',
    '🎉',
    '🎁',
    '💯',
    '🔒',
    '🔑',
    '💰',
    '🏠',
    '⚽',
    '🎵',
  ],
  'People & food': [
    '👍',
    '👎',
    '👏',
    '🙏',
    '👋',
    '🤝',
    '💪',
    '👀',
    '👨‍👩‍👧',
    '🧑‍🏫',
    '🍎',
    '🍌',
    '🥭',
    '🍉',
    '🍞',
    '🍚',
    '🍕',
    '🍔',
    '🍰',
    '☕',
    '🍵',
    '🥤',
    '🚗',
    '✈️',
  ],
};
