import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genrl_downloader/services/state_provider.dart';
import 'package:genrl_downloader/widgets/torrent_selection_dialog.dart';
import 'package:provider/provider.dart';

import 'fake_core_bridge.dart';
import 'test_font_helper.dart';

class _FakeTorrentBridge extends FakeCoreBridge {
  String? lastGrabTarget;
  String? lastGrabCategory;

  @override
  Future<ProcessResult> execute(
    List<String> args, {
    Map<String, String>? environment,
  }) async {
    executed.add(args.join(' '));

    if (args.contains('search')) {
      final results = [
        {
          'title': 'Twenty.Five.Twenty.One.S01.1080p.NF.WEB-DL.DDP2.0.x264',
          'resolution': '1080p',
          'size_text': '18.4 GiB',
          'size_bytes': 19756849561,
          'seeders': 42,
          'leechers': 3,
          'info_hash': 'abcdef1234567890abcdef1234567890abcdef12',
          'magnet':
              'magnet:?xt=urn:btih:abcdef1234567890abcdef1234567890abcdef12',
        },
        {
          'title': 'Twenty.Five.Twenty.One.S01.720p.NF.WEB-DL.x265',
          'resolution': '720p',
          'size_text': '6.2 GiB',
          'size_bytes': 6657199308,
          'seeders': 15,
          'leechers': 1,
          'info_hash': 'fedcba0987654321fedcba0987654321fedcba09',
          'magnet':
              'magnet:?xt=urn:btih:fedcba0987654321fedcba0987654321fedcba09',
        },
      ];
      return ProcessResult(0, 0, jsonEncode(results), '');
    }

    if (args.contains('grab')) {
      final targetIdx = args.indexOf('grab') + 1;
      if (targetIdx < args.length) {
        lastGrabTarget = args[targetIdx];
      }
      final catIdx = args.indexOf('--category');
      if (catIdx != -1 && catIdx + 1 < args.length) {
        lastGrabCategory = args[catIdx + 1];
      }
      return ProcessResult(0, 0, 'Added to queue', '');
    }

    return super.execute(args, environment: environment);
  }
}

void main() {
  setUpAll(() async {
    await loadAppFonts();
  });

  testWidgets(
    'TorrentSelectionDialog displays candidates with size, seeders, and starts download',
    (tester) async {
      final fakeBridge = _FakeTorrentBridge();
      final stateProvider = StateProvider(
        bridge: fakeBridge,
        startPolling: false,
      );
      addTearDown(() => stateProvider.dispose());

      await tester.pumpWidget(
        ChangeNotifierProvider<StateProvider>.value(
          value: stateProvider,
          child: const MaterialApp(
            home: Scaffold(
              body: TorrentSelectionDialog(
                title: 'Twenty Five Twenty One',
                defaultQuery: 'Twenty Five Twenty One',
                mediaKind: 'series',
              ),
            ),
          ),
        ),
      );

      // Initial search should be initiated and settled
      await tester.pump();
      await tester.pumpAndSettle();

      // Verify candidates rendered
      expect(find.text('Select Torrent Option'), findsOneWidget);
      expect(find.text('Twenty Five Twenty One'), findsNWidgets(2));
      expect(
        find.text('Twenty.Five.Twenty.One.S01.1080p.NF.WEB-DL.DDP2.0.x264'),
        findsOneWidget,
      );
      expect(
        find.text('Twenty.Five.Twenty.One.S01.720p.NF.WEB-DL.x265'),
        findsOneWidget,
      );

      // Verify metadata badges (size and seeds) in CyberBadge (uppercased)
      expect(find.text('18.4 GIB'), findsOneWidget);
      expect(find.text('42 SEEDS'), findsOneWidget);
      expect(find.text('6.2 GIB'), findsOneWidget);
      expect(find.text('15 SEEDS'), findsOneWidget);

      // Tap Download on the first torrent candidate
      final downloadButtons = find.widgetWithText(ElevatedButton, 'Download');
      expect(downloadButtons, findsNWidgets(2));

      await tester.tap(downloadButtons.first);
      await tester.pumpAndSettle();

      // Verify grab action was executed with the expected magnet and category
      expect(
        fakeBridge.lastGrabTarget,
        'magnet:?xt=urn:btih:abcdef1234567890abcdef1234567890abcdef12',
      );
      expect(fakeBridge.lastGrabCategory, 'genrl:series');
    },
  );
}
