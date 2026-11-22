import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/api/teaching_library_api.dart';
import 'package:sudarad_mobile/features/radiologist/teaching_library/mind_map_viewer_screen.dart';
import 'package:sudarad_mobile/l10n/generated/app_localizations.dart';

class _FakeApi implements TeachingLibraryApi {
  final List<MindMapCase> cases;
  final bool fail;
  _FakeApi(this.cases, {this.fail = false});

  @override
  Future<List<MindMapCase>> mindMapCases(String mindMapId) async {
    if (fail) throw Exception('403');
    return cases;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _host(Widget child) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );

final _root = MindMapNode(
  id: 'root',
  label: 'Brain tumours',
  children: [MindMapNode(id: 'gbm', label: 'GBM')],
);

void main() {
  test('parses the server shape: summary is the curator note, no report text', () {
    final c = MindMapCase.fromJson({
      'id': 'c1',
      'nodeId': 'gbm',
      'note': 'Ring-enhancing lesion with edema.',
      'study': {
        'modality': 'MR',
        'modalitySubtype': 'BRAIN',
        'description': 'Brain with contrast',
        'center': {'name': 'Twilight'},
      },
    });
    expect(c.summary, 'Ring-enhancing lesion with edema.');
    expect(c.modality, 'MR');
    expect(c.centerName, 'Twilight');
  });

  testWidgets('lists the cases pinned to the current node, with their teaching summary', (tester) async {
    final api = _FakeApi([
      MindMapCase(id: 'c1', nodeId: 'root', summary: 'Start here: overview of enhancement patterns.', modality: 'MR'),
      MindMapCase(id: 'c2', nodeId: 'gbm', summary: 'Other node summary', modality: 'CT'),
    ]);
    await tester.pumpWidget(_host(MindMapViewerScreen(title: 'Maps', root: _root, mindMapId: 'mm-1', api: api)));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('node-cases-heading')), findsOneWidget);
    expect(find.text('Cases (1)'), findsOneWidget);
    expect(find.text('Start here: overview of enhancement patterns.'), findsOneWidget);
    // A case pinned to a different node is not shown on this one.
    expect(find.text('Other node summary'), findsNothing);

    await tester.tap(find.text('GBM'));
    await tester.pumpAndSettle();
    expect(find.text('Other node summary'), findsOneWidget);
    expect(find.text('Start here: overview of enhancement patterns.'), findsNothing);
  });

  testWidgets('a failed case request still shows the tree, without a cases section', (tester) async {
    await tester.pumpWidget(_host(MindMapViewerScreen(
      title: 'Maps',
      root: _root,
      mindMapId: 'mm-1',
      api: _FakeApi(const [], fail: true),
    )));
    await tester.pumpAndSettle();

    expect(find.text('Brain tumours'), findsWidgets);
    expect(find.byKey(const Key('node-cases-heading')), findsNothing);
  });
}
