import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_analytics/onehz.dart' as ana;
import 'package:openstrap_edge/compute/strain_duration.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/activity/day_strain.dart';
import 'package:openstrap_edge/ui2/activity/strain_planner.dart';
import 'package:openstrap_edge/ui2/ui2.dart' show buildTheme;
import 'package:shared_preferences/shared_preferences.dart';

DayStrainData sample(DateTime now) {
  final hr = <double>[
    ...List.filled(85, 77.0),
    ...List.filled(14, 129.0),
    ...List.filled(110, 86.0),
    ...List.filled(23, 116.0),
    ...List.filled(75, 78.0),
  ];
  const zones = [96.0, 115.0, 134.0, 153.0, 172.0];
  final curve = ana.strainCurveFromSeries(
    hr,
    restingHr: 55,
    maxHr: 191,
    quietHrr: .2,
    sex: ana.Sex.male,
  )!;
  final raw = strainBasis(
    observed: hr,
    restingHr: 55,
    maxHr: 191,
    quietHrr: .2,
    sex: ana.Sex.male,
    lower: zones,
    asOf: now.millisecondsSinceEpoch ~/ 1000,
    settled: true,
  )!;
  final load = ana
      .netTrimpAboveQuiet(
        hr,
        restingHr: 55,
        maxHr: 191,
        quietHrr: .2,
        sex: ana.Sex.male,
      )!
      .net;
  final minute = now.hour * 60 + now.minute;
  final grid = List<double?>.filled(1440, null);
  for (var i = 0; i < curve.length && i <= minute; i++) {
    grid[minute - i] = curve[curve.length - 1 - i];
  }
  return DayStrainData(
    day: now,
    curve: grid,
    strain: curve.last,
    basis: StrainBasis.read(raw, load, curve.last),
    goal: const {'low': 10, 'high': 12},
    zoneLowerBpm: zones,
    zoneMin: const [0, 37, 0, 0, 0],
    peakHr: 129,
    wornMin: hr.length,
  );
}

Future<void> loadFonts() async {
  for (final family in ['Manrope', '.SF Pro Text']) {
    final loader = FontLoader(family);
    for (final weight in [400, 500, 600, 700, 800]) {
      loader.addFont(
        rootBundle.load('assets/fonts/Manrope/Manrope-$weight.ttf'),
      );
    }
    await loader.load();
  }
  await (FontLoader('packages/lucide_icons_flutter/Lucide')..addFont(
        rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
      ))
      .load();
}

// Opt-in local previews of the actual screen, using synthetic data only.
Future<void> capture(WidgetTester t, GlobalKey key, String name) async {
  if (!const bool.fromEnvironment('PLANNER_PREVIEW')) return;
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File(
      'build/strain-$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  testWidgets('narrow phone with large text keeps the target controls usable', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    final data = sample(DateTime.now());
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: MediaQuery(
          data: MediaQueryData.fromView(
            t.view,
          ).copyWith(textScaler: TextScaler.linear(1.6)),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: StrainPlanner(
                basis: data.basis!,
                goal: data.goal,
                refresh: () async {},
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Strain target up'));
    await t.pumpAndSettle();
    expect(t.widget<Slider>(find.byType(Slider)).value, 11.1);
    await t.ensureVisible(find.text('Use coach target'));
    await t.tap(find.text('Use coach target'));
    await t.pumpAndSettle();
    expect(t.widget<Slider>(find.byType(Slider)).value, 11);
    await t.pumpWidget(const SizedBox.shrink());
  });

  for (final mode in Brightness.values) {
    testWidgets('Day strain controls in ${mode.name} mode', (t) async {
      SharedPreferences.setMockInitialValues({});
      final key = GlobalKey();
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      final data = sample(DateTime.now());
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(mode),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: DayStrainDetail(data: data),
          ),
        ),
      );
      await t.pumpAndSettle();
      final planner = find.byType(StrainPlanner);
      final slider = find.byType(Slider);
      double target() => t.widget<Slider>(slider).value;
      void checkMinutes() {
        final now = DateTime.now();
        final remaining = DateTime(
          now.year,
          now.month,
          now.day + 1,
        ).difference(now).inMinutes;
        final options = data.basis!.options(target(), remaining);
        final labels = find
            .descendant(of: planner, matching: find.byType(Text))
            .evaluate()
            .map((e) => (e.widget as Text).data)
            .toList();
        for (final option in options) {
          expect(labels, contains('${option.bpm} bpm'));
          expect(
            labels,
            contains(
              option.minutes == null ? 'Beyond today' : '${option.minutes} min',
            ),
          );
        }
      }

      expect(target(), 11);
      checkMinutes();
      await Scrollable.ensureVisible(t.element(planner), alignment: .17);
      await t.pumpAndSettle();
      await capture(t, key, mode.name);
      await t.tap(find.byTooltip('Strain target up'));
      await t.pumpAndSettle();
      expect(target(), 11.1);
      await t.tap(find.byTooltip('Strain target down'));
      await t.pumpAndSettle();
      expect(target(), 11);
      await t.drag(slider, const Offset(28, 0));
      await t.pumpAndSettle();
      expect(target(), greaterThan(11));
      checkMinutes();
      await capture(t, key, '${mode.name}-edited');
      await t.tap(find.text('Use coach target'));
      await t.pumpAndSettle();
      expect(target(), 11);
      await t.drag(slider, const Offset(-180, 0));
      await t.pumpAndSettle();
      expect(find.text('Strain target met'), findsOneWidget);
      await capture(t, key, '${mode.name}-met');
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
