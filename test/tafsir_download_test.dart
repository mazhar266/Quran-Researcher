import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:quran_app/data/cdn_catalog.dart';
import 'package:quran_app/data/db.dart';
import 'package:quran_app/data/downloads.dart';
import 'package:quran_app/data/prefs.dart';
import 'package:quran_app/features/reader/tafsir_sheet.dart';
import 'package:quran_app/l10n/l10n.dart';

class _TestDownloads extends ModuleDownloadsNotifier {
  @override
  Map<String, ModuleInstallStatus> build() => {};

  @override
  Future<void> download(String id) async {
    final size = downloadableModules[id]!.sizeBytes;
    state = {id: ModuleDownloading(received: size ~/ 2, total: size)};
  }

  void finish(CdnModule module) {
    state = {module.id: const ModuleInstalled()};
    ref.invalidate(moduleDbProvider(module.fileName));
  }
}

void main() {
  testWidgets('missing tafsir offers download, shows progress, then opens', (
    tester,
  ) async {
    const slug = 'bn-tafsir-abu-bakr-zakaria';
    final module = tafsirModule(slug);
    final downloads = _TestDownloads();
    SharedPreferences.setMockInitialValues({
      'settings': '{"tafsirBook":"$slug"}',
    });
    final prefs = await SharedPreferences.getInstance();
    var installed = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          moduleStatusProvider.overrideWith(() => downloads),
          moduleDbProvider.overrideWith((ref, name) async {
            if (!installed) throw ModuleNotDownloadedException(name);
            final db = AppDatabase(NativeDatabase(File('assets/db/$name')));
            ref.onDispose(db.close);
            return db;
          }),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: Text('Reader')),
        ),
      ),
    );
    showTafsirSheet(tester.element(find.text('Reader')), '6:1');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    final button = find.textContaining('Download ·');
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pump();
    final progress = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(progress.value, 0.5);
    expect(find.text('Cancel'), findsOneWidget);

    installed = true;
    downloads.finish(module);
    await tester.pumpAndSettle();
    final content = tester.widget<HtmlWidget>(find.byType(HtmlWidget));
    expect(content.html, contains(RegExp(r'[\u0980-\u09FF]')));
  });
}
