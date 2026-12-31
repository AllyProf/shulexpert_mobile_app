import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../dashboard/presentation/widgets/home_chrome.dart';
import '../../math_toolkit/presentation/math_common.dart';

class LearningHubScreen extends StatelessWidget {
  const LearningHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, Color, String, String)>[
      (
        Icons.public_rounded,
        const Color(0xFF1565C0),
        mt(context, 'Atlasi ya jiografia', 'Geography Atlas'),
        '/learning/geography',
      ),
      (
        Icons.rocket_launch_rounded,
        const Color(0xFF5E35B1),
        mt(context, 'Uchunguzi wa anga', 'Space Explorer'),
        '/learning/space',
      ),
      (
        Icons.accessibility_new_rounded,
        const Color(0xFFC62828),
        mt(context, 'Mwili wa binadamu', 'Human Body Explorer'),
        '/learning/body',
      ),
      (
        Icons.landscape_rounded,
        const Color(0xFF2E7D32),
        mt(context, 'Safari za mtandaoni', 'Virtual Field Trips'),
        '/learning/trips',
      ),
      (
        Icons.thermostat_rounded,
        const Color(0xFFEF6C00),
        mt(context, 'Mabadiliko ya tabianchi', 'Climate Simulator'),
        '/learning/climate',
      ),
      (
        Icons.diversity_3_rounded,
        const Color(0xFF00897B),
        mt(context, 'Utamaduni wa dunia', 'World Culture Explorer'),
        '/learning/culture',
      ),
      (
        Icons.bolt_rounded,
        const Color(0xFFF9A825),
        mt(context, 'Maabara ya fizikia', 'Physics Lab'),
        '/learning/physics',
      ),
      (
        Icons.science_rounded,
        const Color(0xFF8E24AA),
        mt(context, 'Maabara ya kemia', 'Chemistry Lab'),
        '/learning/chemistry',
      ),
      (
        Icons.biotech_rounded,
        const Color(0xFF43A047),
        mt(context, 'Maabara ya biolojia', 'Biology Lab'),
        '/learning/biology',
      ),
      (
        Icons.water_drop_rounded,
        const Color(0xFF0277BD),
        mt(context, 'Sayansi ya dunia', 'Earth Science'),
        '/learning/earth',
      ),
    ];
    return MathPage(
      title: mt(context, 'Kujifunza kwa 3D', 'Interactive Learning'),
      subtitle: mt(context, 'Chunguza kwa 3D na AR', 'Explore in 3D and AR'),
      children: [
        HomeServicesActionGrid(
          items: [
            for (final item in items)
              (
                item.$1,
                context.palette.isDark
                    ? Color.lerp(item.$2, Colors.white, 0.4)!
                    : item.$2,
                item.$3,
                () => context.push(item.$4),
              ),
          ],
        ),
      ],
    );
  }
}
