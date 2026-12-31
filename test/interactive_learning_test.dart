import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_xpert/core/l10n/locale_provider.dart';
import 'package:shule_xpert/features/explorers/data/glb_model.dart';
import 'package:shule_xpert/features/explorers/presentation/climate_screen.dart';
import 'package:shule_xpert/features/explorers/presentation/explorer_screen.dart';
import 'package:shule_xpert/features/explorers/presentation/geography_screen.dart';
import 'package:shule_xpert/features/explorers/presentation/learning_hub_screen.dart';
import 'package:shule_xpert/features/explorers/presentation/science_lab_screen.dart';
import 'package:shule_xpert/features/explorers/presentation/science_scene.dart';
import 'package:shule_xpert/features/math_toolkit/presentation/math_common.dart';
import 'package:shule_xpert/features/notebook/notebook_screen.dart';

const capture = bool.fromEnvironment('CAPTURE_EXPLORERS');

class _Alarms implements NotebookAlarms {
  final scheduled = <String, NotebookNote>{};
  @override
  Future<void> schedule(String owner, NotebookNote note) async {
    scheduled[note.id] = note;
  }

  @override
  Future<void> cancel(String owner, String noteId) async {
    scheduled.remove(noteId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocaleProvider locale;
  final boundaryKey = GlobalKey();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    locale = LocaleProvider();
    await locale.setLang(AppLang.en);
  });

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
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
        final icons = File(
          '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        );
        if (icons.existsSync()) {
          final bytes = await icons.readAsBytes();
          await (FontLoader(
            'MaterialIcons',
          )..addFont(Future.value(ByteData.view(bytes.buffer)))).load();
        }
      });
    }
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: locale,
        child: RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(debugShowCheckedModeBanner: false, home: screen),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (!capture) return;
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('${Directory.systemTemp.path}/explorer_shots')
        ..createSync(recursive: true);
      File('${dir.path}/new_$name.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('notebook creates custom categories and edits urgent notes', (
    tester,
  ) async {
    await show(tester, const NotebookScreen());
    await tester.tap(find.text('New note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('note-title')), 'Exam');
    await tester.enterText(
      find.byKey(const ValueKey('note-content')),
      'Read chapter one',
    );
    await tester.tap(find.text('Lists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Numbered list'));
    await tester.pumpAndSettle();
    final content = tester.widget<TextField>(
      find.byKey(const ValueKey('note-content')),
    );
    expect(content.controller!.text, '1. Read chapter one');

    await tester.tap(find.text('Emoji'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('😀'));
    await tester.pumpAndSettle();
    expect(content.controller!.text, contains('😀'));

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('note-category')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.byKey(const ValueKey('note-category')),
      'My science class',
    );
    await tester.ensureVisible(find.text('Urgent'));
    await tester.tap(find.text('Urgent'));
    await tester.pumpAndSettle();
    await shot(tester, 'note_editor');
    await tester.scrollUntilVisible(
      find.text('Save note'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Save note'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ChoiceChip, 'My science class'), findsOneWidget);
    final title = tester.widget<Text>(find.text('Exam'));
    expect(title.style!.color, const Color(0xFFD32F2F));
    await shot(tester, 'notebook');

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit note'), findsOneWidget);
    await close(tester);
  });

  testWidgets('learning hub contains science labs and no notebook', (
    tester,
  ) async {
    await show(tester, const LearningHubScreen());
    expect(find.text('My Notebook'), findsNothing);
    for (final name in [
      'Physics Lab',
      'Chemistry Lab',
      'Biology Lab',
      'Earth Science',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    await close(tester);
  });

  for (final subject in ScienceSubject.values) {
    testWidgets('${subject.name} experiments animate and export to AR', (
      tester,
    ) async {
      await show(tester, ScienceLabScreen(subject: subject));
      final options = tester
          .widget<MathSelect>(find.byType(MathSelect).first)
          .options;
      for (final option in options) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
        await tester.pump();
        tester
            .widget<MathSelect>(
              find.byWidgetPredicate(
                (w) => w is MathSelect && w.label == 'Experiment',
              ),
            )
            .onChanged(option);
        await tester.pump();
        final play = find.byTooltip('Play animation');
        await tester.ensureVisible(play);
        await tester.tap(play);
        await tester.pump(const Duration(milliseconds: 40));
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 40));
        }
        await tester.tap(find.byTooltip('Pause animation'));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: option);
        final viewer = tester.widget<ScienceViewer>(find.byType(ScienceViewer));
        final scene = viewer.buildScene(viewer.time);
        final model = GlbModel.parse(scene.toGlb());
        expect(model.triangles, isNotEmpty, reason: option);
        await shot(
          tester,
          '${subject.name}_${option.replaceAll(' ', '_').toLowerCase()}',
        );
      }
      await close(tester);
    });
  }

  testWidgets('geography tour moves between continents', (tester) async {
    await show(tester, const GeographyScreen());
    await tester.tap(find.text('Start tour'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(find.text('Africa'), findsWidgets);
    await shot(tester, 'geography');
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(find.text('Asia'), findsWidgets);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  final explorers = <String, Widget>{
    'space': const ExplorerScreen(kind: ExplorerKind.space),
    'body': const ExplorerScreen(kind: ExplorerKind.body),
    'trips': const ExplorerScreen(kind: ExplorerKind.trips),
    'culture': const ExplorerScreen(kind: ExplorerKind.culture),
    'climate': const ClimateScreen(),
  };
  for (final entry in explorers.entries) {
    testWidgets('${entry.key} animation plays and pauses', (tester) async {
      await show(tester, entry.value);
      final play = find.text('Play animation').first;
      await tester.ensureVisible(play);
      await tester.tap(play);
      await tester.pump();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.takeException(), isNull);
      await shot(tester, entry.key);
      await tester.tap(find.text('Pause animation').first);
      await tester.pumpAndSettle();
      await close(tester);
    });
  }
  test('notebook alarms are scheduled and cancelled', () async {
    final original = NotebookStore.alarms;
    final alarms = _Alarms();
    NotebookStore.alarms = alarms;
    addTearDown(() => NotebookStore.alarms = original);
    final store = NotebookStore('alarm');
    final note = NotebookNote(
      id: 'n',
      title: 'Exam',
      content: 'Revise',
      category: 'Physics',
      pinned: false,
      updated: DateTime.now(),
      urgent: true,
      emoji: '📚',
      alarmAt: DateTime.now().add(const Duration(hours: 1)),
    );
    await store.save(note);
    expect(alarms.scheduled.keys, contains('n'));
    final loaded = (await store.load()).single;
    expect(loaded.urgent, isTrue);
    expect(loaded.emoji, '📚');
    await store.save(
      NotebookNote(
        id: 'n',
        title: note.title,
        content: note.content,
        category: note.category,
        pinned: false,
        updated: DateTime.now(),
      ),
    );
    expect(alarms.scheduled, isEmpty);
    await store.save(note);
    await store.delete('n');
    expect(alarms.scheduled, isEmpty);
  });
}
