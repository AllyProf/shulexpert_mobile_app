import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_xpert/core/l10n/locale_provider.dart';
import 'package:shule_xpert/features/explorers/data/explorer_content.dart';
import 'package:shule_xpert/features/explorers/data/glb_model.dart';
import 'package:shule_xpert/features/explorers/presentation/climate_screen.dart';
import 'package:shule_xpert/features/explorers/presentation/explorer_screen.dart';
import 'package:shule_xpert/features/explorers/presentation/geography_screen.dart';
import 'package:shule_xpert/features/notebook/notebook_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all explorer models load from GLB files', () async {
    final names = <String>{
      'earth',
      'climate',
      'volcano',
      for (final item in [
        ...spaceItems,
        ...bodyItems,
        ...fieldTripItems,
        ...cultureItems,
      ]) ...[item.model, if (item.flagModel.isNotEmpty) item.flagModel],
    };
    for (final name in names) {
      final model = await GlbModel.load(name);
      expect(model.triangles, isNotEmpty, reason: name);
    }
  });

  test('notebook stores, updates and separates user notes', () async {
    SharedPreferences.setMockInitialValues({});
    final a = NotebookStore('a');
    final b = NotebookStore('b');
    final note = NotebookNote(
      id: '1',
      title: 'Lesson',
      content: 'Plants need sunlight.',
      category: 'Science',
      pinned: false,
      updated: DateTime(2026),
    );
    await a.save(note);
    expect((await a.load()).single.title, 'Lesson');
    expect(await b.load(), isEmpty);
    await a.save(note.copyWith(pinned: true));
    expect((await a.load()).single.pinned, isTrue);
    await a.delete('1');
    expect(await a.load(), isEmpty);
  });

  test('climate changes affect the ecosystem', () {
    const healthy = ClimateState();
    const damaged = ClimateState(
      deforestation: 90,
      pollution: 80,
      rainfall: 200,
      warming: 4,
    );
    expect(damaged.biodiversity, lessThan(healthy.biodiversity));
    expect(damaged.water, lessThan(healthy.water));
    expect(damaged.hidden.contains('trees_0'), isTrue);
  });

  testWidgets('learning screens render on a phone', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final locale = LocaleProvider();
    await locale.setLang(AppLang.en);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const capture = bool.fromEnvironment('CAPTURE_EXPLORERS');
    if (capture) {
      await tester.runAsync(() async {
        final file = File('C:/Windows/Fonts/arial.ttf');
        if (file.existsSync()) {
          final bytes = await file.readAsBytes();
          for (final family in ['Century Gothic', 'Roboto']) {
            await (FontLoader(
              family,
            )..addFont(Future.value(ByteData.view(bytes.buffer)))).load();
          }
        }
      });
    }

    final screens = <String, Widget>{
      'notebook': const NotebookScreen(),
      'geography': const GeographyScreen(),
      'space': const ExplorerScreen(kind: ExplorerKind.space),
      'earth': const ExplorerScreen(
        kind: ExplorerKind.space,
        initialItem: 'Earth',
      ),
      'body': const ExplorerScreen(kind: ExplorerKind.body),
      'trips': const ExplorerScreen(kind: ExplorerKind.trips),
      'culture': const ExplorerScreen(
        kind: ExplorerKind.culture,
        initialItem: 'Japan',
      ),
      'mexico': const ExplorerScreen(
        kind: ExplorerKind.culture,
        initialItem: 'Mexico',
      ),
      'climate': const ClimateScreen(),
    };

    for (final entry in screens.entries) {
      final key = GlobalKey();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: locale,
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: entry.value,
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: entry.key);

      if (capture) {
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('${Directory.systemTemp.path}/explorer_shots')
            ..createSync(recursive: true);
          File('${dir.path}/${entry.key}.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
        });
      }

      if (entry.key == 'notebook') {
        await tester.tap(find.text('New note'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'My lesson');
        await tester.enterText(find.byType(TextField).at(1), 'Remember this.');
        await tester.ensureVisible(find.text('Save note'));
        await tester.tap(find.text('Save note'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Yes'));
        await tester.pumpAndSettle();
        expect(find.text('My lesson'), findsOneWidget);
      }
      if (entry.key == 'geography') {
        await tester.tap(find.text('3D Globe'));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 500)),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });
}
