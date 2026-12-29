import 'dart:math';

import 'package:flutter/material.dart';

import '../core/battery.dart';
import '../core/theme.dart';
import '../widgets/dusk_sky.dart';
import '../widgets/common.dart' show confirm, toast;

/// What Nudge used on this phone, from Advanced settings. Nothing leaves the
/// phone here; [share] hands the same numbers to another app as a file.
class BatteryPage extends StatefulWidget {
  final Future<BatterySummary> Function() load;
  final Future<void> Function()? share;
  final Future<void> Function()? clear;
  const BatteryPage({super.key, required this.load, this.share, this.clear});

  @override
  State<BatteryPage> createState() => _BatteryPageState();
}

class _BatteryPageState extends State<BatteryPage> {
  late Future<BatterySummary> _summary = widget.load();
  bool _busy = false;

  Future<void> _refresh({bool clear = false}) async {
    if (_busy) return;
    if (clear) {
      final yes = await confirm(
        context,
        'Clear battery report?',
        'Delete the usage history saved by Nudge on this phone and start counting again.',
        'Clear',
      );
      if (!mounted || !yes) return;
    }
    setState(() => _busy = true);
    try {
      if (clear) await widget.clear!();
      if (!mounted) return;
      final summary = widget.load();
      setState(() {
        _summary = summary;
      });
      await summary;
      if (clear && mounted) toast(context, 'Battery report cleared');
    } on Exception {
      if (mounted) {
        toast(
          context,
          clear ? 'Couldn’t clear the report.' : 'Couldn’t refresh the report.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _time(Duration d) => d.inDays >= 2
      ? '${d.inDays} days'
      : d.inHours >= 1
      ? '${d.inHours} h ${d.inMinutes % 60} min'
      : d.inMinutes >= 1
      ? '${d.inMinutes} min ${d.inSeconds % 60} s'
      : '${d.inSeconds} s';

  static String _size(int bytes) => bytes >= 1000000
      ? '${(bytes / 1000000).toStringAsFixed(1)} MB'
      : '${(bytes / 1000).toStringAsFixed(bytes < 10000 ? 1 : 0)} kB';

  static String _power(int uah) => uah >= 100000
      ? '${(uah / 1000).round()} mAh'
      : '${(uah / 1000).toStringAsFixed(uah < 10000 ? 2 : 1)} mAh';

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Battery report'),
        ),
        titleSpacing: 0,
        foregroundColor: skin.onBackdrop,
        backgroundColor: skin.strong,
        systemOverlayStyle: skin.bars,
        flexibleSpace: skin.isDusk
            ? CustomPaint(
                painter: const DuskSky(planet: false),
                child: const SizedBox.expand(),
              )
            : DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: skin.backdrop),
                ),
                child: const SizedBox.expand(),
              ),
        actions: [
          if (widget.clear != null)
            IconButton(
              tooltip: 'Clear battery report',
              onPressed: _busy ? null : () => _refresh(clear: true),
              icon: const Icon(Icons.delete_outline_rounded, size: 21),
            ),
          IconButton(
            tooltip: 'Refresh battery report',
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          if (widget.share case final share?)
            IconButton(
              tooltip: 'Share as a file',
              onPressed: _busy ? null : share,
              icon: const Icon(Icons.ios_share_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder(
          future: _summary,
          builder: (context, got) {
            final all = got.data;
            if (all == null) {
              return Center(
                child: got.hasError
                    ? Text('Could not read it', style: skin.rowNote)
                    : CircularProgressIndicator(color: skin.accent),
              );
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: all.isEmpty ? _nothing(skin) : _numbers(skin, all),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _nothing(Skin skin) => [
    const SizedBox(height: 48),
    Icon(Icons.battery_std_rounded, size: 48, color: skin.muted),
    const SizedBox(height: 12),
    Text(
      'Nothing noted yet',
      textAlign: TextAlign.center,
      style: skin.rowTitle,
    ),
    const SizedBox(height: 4),
    Text(
      'Nudge notes what it uses every half hour. Look again later.',
      textAlign: TextAlign.center,
      style: skin.rowNote,
    ),
  ];

  List<Widget> _numbers(Skin skin, BatterySummary all) {
    final says = all.uah > 0;
    Widget card(List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: skin.card,
        shape: skin.kit.edge(skin, 18, raised: false),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(children: children),
        ),
      ),
    );
    Widget row(String name, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: skin.rowTitle.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 12),
          Text(value, style: skin.rowNote.copyWith(color: skin.ink)),
        ],
      ),
    );
    return [
      card([
        const SizedBox(height: 14),
        Text(
          says ? _power(all.uah) : _time(Duration(milliseconds: all.cpuMs)),
          style: TextStyle(
            color: skin.ink,
            fontSize: 34,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${says ? 'of battery' : 'of processor time'} '
          'in the last ${_time(all.length)}',
          textAlign: TextAlign.center,
          style: skin.rowNote,
        ),
        if (!says) ...[
          const SizedBox(height: 4),
          Text(
            'This phone does not tell apps how much battery they used',
            textAlign: TextAlign.center,
            style: skin.rowNote,
          ),
        ],
        if (all.days.length > 1) ...[
          const SizedBox(height: 18),
          _Days(all.days),
          const SizedBox(height: 6),
          Text(
            'Day by day. The last bar is the past 24 hours',
            textAlign: TextAlign.center,
            style: skin.rowNote,
          ),
        ],
        const SizedBox(height: 14),
      ]),
      card([
        row('Nudge on the screen', _time(all.open)),
        if (says)
          row('Processor time', _time(Duration(milliseconds: all.cpuMs))),
        if (all.radioMs > 0)
          row('Radio time', _time(Duration(milliseconds: all.radioMs))),
        row('Data received', _size(all.down)),
        row('Data sent', _size(all.up)),
      ]),
      card([
        row('Connections open now', '${all.connections} of ${all.mailboxes}'),
        row('Connections lost', '${all.breaks}'),
        row('Packets sent', '${all.sent}'),
        row('Packets received', '${all.got}'),
      ]),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          'Noted every half hour, for a month at most. It stays on this '
          'phone, and has no names and no messages in it.',
          style: skin.rowNote,
        ),
      ),
    ];
  }
}

/// A bar for each day, the highest as tall as the box.
class _Days extends StatelessWidget {
  final List<int> days;
  const _Days(this.days);

  @override
  Widget build(BuildContext context) {
    final skin = context.skin, most = max(1, days.reduce(max));
    return Semantics(
      label: 'Use of each of the last ${days.length} days',
      child: SizedBox(
        height: 72,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final (i, day) in days.indexed)
              Container(
                width: 22,
                height: max(4, 72 * day / most),
                margin: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: i == days.length - 1
                      ? skin.accent
                      : skin.accent.withValues(alpha: .45),
                  borderRadius: skin.round(6),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
