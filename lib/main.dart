import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'compare.dart';

void main() => runApp(
  const MaterialApp(debugShowCheckedModeBanner: false, home: PenProbe()),
);

/// Captures one synthetic stroke per mode in the same view as the Win32 hook.
class PenProbe extends StatefulWidget {
  const PenProbe({super.key});

  @override
  State<PenProbe> createState() => _PenProbeState();
}

class _PenProbeState extends State<PenProbe> {
  static const channel = MethodChannel('pen_probe');
  final moves = <Point>[];
  final dartRows = StringBuffer();
  final report = <String>[];
  int downs = 0, ups = 0;
  bool running = false;
  String status = 'Keep this window in front during the two short strokes.';

  final automated = Platform.environment['PEN_PROBE_AUTORUN'] == '1';

  @override
  void initState() {
    super.initState();
    if (automated) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (mounted) await run();
      });
    }
  }

  void record(PointerEvent event) {
    if (!running || event.kind != PointerDeviceKind.stylus) return;
    if (event is PointerDownEvent) {
      downs++;
    } else if (event is PointerUpEvent) {
      ups++;
    } else if (event is PointerMoveEvent) {
      final dpr = View.of(context).devicePixelRatio;
      final p = (
        (event.position.dx * dpr).round(),
        (event.position.dy * dpr).round(),
      );
      moves.add(p);
      dartRows.writeln(
        '${moves.length},${p.$1},${p.$2},${event.pressure},${event.timeStamp.inMicroseconds}',
      );
    }
  }

  Future<void> run() async {
    final directory = Directory(
      automated
          ? 'probe-results'
          : 'synthetic-${DateTime.now().millisecondsSinceEpoch}',
    );
    setState(() {
      running = true;
      report.clear();
    });
    try {
      await directory.create();
      final summary = File('${directory.path}/summary.txt');
      await summary.writeAsString(
        'Synthetic PT_PEN on ${Platform.operatingSystemVersion}\n',
      );
      for (final mode in ['normal', 'stress']) {
        setState(() => status = 'Running $mode · keep this window in front');
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (!mounted) return;
        moves.clear();
        dartRows.clear();
        downs = ups = 0;
        await channel.invokeMethod<void>('start', mode == 'stress');
        String? native;
        do {
          await Future<void>.delayed(const Duration(milliseconds: 125));
          native = await channel.invokeMethod<String>('poll');
        } while (native == null);
        final outcome = compareStroke(native, moves, downs, ups);
        final dart = dartRows.toString();
        final line = '$mode · $outcome · Dart down/up $downs/$ups';
        report.add(line);
        await File('${directory.path}/$mode-win32.csv').writeAsString(
          'message,count,newest_index,x_px,y_px,pressure,qpc\n$native',
        );
        await File('${directory.path}/$mode-dart.csv')
            .writeAsString('move,x_px,y_px,pressure,dispatch_us\n$dart');
        await summary.writeAsString('$line\n', mode: FileMode.append);
      }
      status = 'Saved to ${directory.absolute.path}';
    } on PlatformException catch (error) {
      status = 'No verdict · ${error.message}';
    } on FileSystemException catch (error) {
      status = 'Unable to save · ${error.message}';
    } finally {
      if (automated) {
        await File('${directory.path}/status.txt').writeAsString(status);
        exit(report.length == 2 ? 0 : 2);
      }
      if (mounted) setState(() => running = false);
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: record,
    onPointerMove: record,
    onPointerUp: record,
    child: Scaffold(
      backgroundColor: const Color(0xfff4f6fc),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Windows pen sample test',
                style: TextStyle(fontSize: 27, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              const Text(
                'Synthetic pen   /   Normal and delayed message handling',
              ),
              const SizedBox(height: 28),
              for (final line in report)
                Padding(padding: const EdgeInsets.all(6), child: Text(line)),
              Text(status, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: running ? null : run,
                child: const Text('Run both strokes'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
