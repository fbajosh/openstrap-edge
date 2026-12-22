import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../compute/strain_duration.dart';
import '../../data/day_label.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/decimal_text.dart';
import '../ui2.dart' show Section, Surface;

class StrainPlanner extends StatefulWidget {
  const StrainPlanner({super.key, required this.basis, required this.goal,
      required this.refresh});

  final StrainBasis basis;
  final Map? goal;
  final Future<void> Function() refresh;

  @override
  State<StrainPlanner> createState() => _StrainPlannerState();
}

class _StrainPlannerState extends State<StrainPlanner> {
  static const _key = 'strain_planner_daily_goal';
  late final String _day;
  late final Timer _timer;
  SharedPreferences? _prefs;
  double? _manual;
  bool _edited = false;

  @override
  void initState() {
    super.initState();
    _day = todayLabel();
    _restore();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() {});
        widget.refresh();
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      _prefs = prefs;
      if (_edited) {
        _save();
        return;
      }
      final pair = prefs.getStringList(_key);
      if (pair == null || pair.length != 2 || pair.first != _day) return;
      final value = double.tryParse(pair.last);
      if (value != null && value >= 0 && value <= 21) {
        setState(() => _manual = value);
      }
    } catch (_) {
      // Planning still works in memory when preferences are unavailable.
    }
  }

  Future<void> _save() async {
    if (!_edited || todayLabel() != _day) return;
    try {
      if (_manual == null) {
        await _prefs?.remove(_key);
      } else {
        await _prefs?.setStringList(_key, [_day, '$_manual']);
      }
    } catch (_) {
      // Keep this session's choice.
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.basis;
    final now = DateTime.now();
    final stamp = DateTime.fromMillisecondsSinceEpoch(b.asOf * 1000);
    if (todayLabel() != _day || dayLabelOf(stamp) != _day ||
        stamp.isAfter(now)) return const SizedBox.shrink();
    final horizon = DateTime(now.year, now.month, now.day + 1)
        .difference(now).inMinutes;
    final l = AppLocalizations.of(context);
    final goal = widget.goal;
    final lo = goal?['low'], hi = goal?['high'];
    final coach = lo is num && hi is num && lo >= 0 && hi <= 21 && lo <= hi
        ? ((lo + hi) * 5).round() / 10 : null;
    final target = _manual ?? coach;
    final time = TimeOfDay.fromDateTime(stamp).format(context);
    final label = l?.plannerTarget ?? 'Strain target';
    final units = l?.activityZonesBpmUnit ?? 'bpm';
    final theme = Theme.of(context).textTheme;
    return Section(label, Surface(child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [
          Text('${l?.dayStrainTitle ?? 'Day strain'}  ${displayFixed(b.current, 1)}'),
          Text('$label  ${target == null ? '—' : displayFixed(target, 1)}',
              style: theme.titleMedium),
        ]),
        Text(l?.plannerAsOf(time) ?? 'Based on readings through $time',
            style: theme.bodySmall),
        if (!b.settled) Text(l?.plannerCalibrating ?? 'Baseline still calibrating'),
        if (now.difference(stamp).inMinutes >= 15)
          Text(l?.plannerStale ?? 'Sync to include more recent activity.'),
        Semantics(label: label, child: Slider(
          min: 0, max: 21, divisions: 210,
          value: target ?? b.current,
          semanticFormatterCallback: (v) => displayFixed(v, 1),
          onChanged: (v) => setState(() {
            _edited = true;
            _manual = (v * 10).round() / 10;
          }),
          onChangeEnd: (_) => _save(),
        )),
        if (coach != null)
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            Text('${l?.plannerCoach ?? 'Coach'}  ${displayFixed((lo as num).toDouble(), 1)}–${displayFixed((hi as num).toDouble(), 1)}'),
            if (_manual != null)
              TextButton(onPressed: () {
                setState(() { _edited = true; _manual = null; });
                _save();
              }, child: Text(l?.plannerReset ?? 'Use coach target')),
          ]),
        if (target == null)
          Text(l?.plannerSet ?? 'Set a target to estimate training time.')
        else if (b.current >= target)
          Text(l?.homeStrainTargetMet ?? 'Strain target met')
        else ...[
          Text(l?.plannerChoose ?? 'Choose one steady effort'),
          for (final row in b.options(target, horizon))
            Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Wrap(
              alignment: WrapAlignment.spaceBetween, spacing: 8, children: [
                Text('${l?.activityLiveZoneLabel(row.zone) ?? 'Zone ${row.zone}'}   ${row.bpm} $units'),
                Text(row.minutes != null
                    ? (l?.plannerMinutes(row.minutes!) ?? '${row.minutes} min')
                    : row.canRise
                        ? (l?.plannerLate ?? 'Beyond today')
                        : (l?.plannerFlat ?? 'No added strain'),
                    style: theme.titleMedium),
              ],
            )),
          Text(l?.plannerNote ?? 'Estimates assume constant heart rate and exclude other activity.',
              style: theme.bodySmall),
        ],
      ],
    )));
  }
}
