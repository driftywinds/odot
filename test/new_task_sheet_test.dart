// The composer's preview line: typing parses on the device with the app's own
// grammar and shows what was recognised, with no network involved.
//
// A recording repo keeps save timing independent of SQLite. Field merging
// is tested separately in compose_task_test.dart.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/api/api_client.dart';
import 'package:odot/src/api/cookie_jar.dart';
import 'package:odot/src/data/clock.dart';
import 'package:odot/src/data/db.dart';
import 'package:odot/src/data/models.dart';
import 'package:odot/src/data/repo.dart';
import 'package:odot/src/data/sync_engine.dart';
import 'package:odot/src/ui/new_task_sheet.dart';
import 'package:odot/src/ui/parse_style.dart';
import 'package:odot/src/ui/widgets.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _RecordingRepo extends Fake implements Repo {
  final saved = <Task>[];

  @override
  Future<List<Task>> tasks() async => const [];

  @override
  Future<Task> createTask(
    String title, {
    String? projectId,
    Map<String, Object?> extra = const {},
  }) async {
    final task = Task('created', {'title': title, ...extra});
    saved.add(task);
    return task;
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<Repo> buildRepo(WidgetTester tester) async {
    late Repo repo;
    await tester.runAsync(() async {
      final db = await OdotDb.open(path: inMemoryDatabasePath);
      final clock = await HybridClock.load(db);
      final client = ApiClient(
        baseUrl: Uri.parse('http://127.0.0.1:1'),
        jar: CookieJar(),
      );
      final engine = SyncEngine(db: db, client: client, clock: clock);
      await engine.open();
      repo = Repo(db: db, clock: clock, engine: engine);
    });
    return repo;
  }

  /// Types a line; the debounce is a `Timer` on the fake clock, so the pump
  /// advances it and the parse runs.
  Future<void> type(WidgetTester tester, String line) async {
    await tester.enterText(find.byType(TextField).first, line);
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('Done saves the last edit before the preview catches up', (
    tester,
  ) async {
    final repo = _RecordingRepo();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                builder: (_) => NewTaskSheet(repo: repo, projects: const []),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await type(tester, 'call Pat');
    await tester.enterText(find.byType(TextField).first, 'call Sam p1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(repo.saved.single.title, 'call Sam');
    expect(repo.saved.single.priority, 1);
    expect(find.byType(NewTaskSheet), findsNothing);
  });

  testWidgets('the line under the input explains what was understood', (
    tester,
  ) async {
    final repo = await buildRepo(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    expect(find.textContaining('Type a task'), findsOneWidget);

    await type(tester, 'call Sam tomorrow 3pm p1');

    expect(
      find.textContaining('No date, repeat or project understood yet'),
      findsNothing,
    );
    // The Inbox chip, then one card per attribute: the due phrase splits into a
    // date card and a time card, because the two cannot share one colour.
    expect(find.byType(ValueChip), findsNWidgets(4));
  });

  testWidgets('each attribute wears its own icon and colour', (tester) async {
    final repo = await buildRepo(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    await type(tester, 'call Sam tomorrow 3pm p1');

    final cards = tester.widgetList<ValueChip>(find.byType(ValueChip)).toList();
    final surface = Theme.of(tester.element(find.byType(ValueChip).first))
        .colorScheme
        .surfaceContainerLow;
    ValueChip cardWith(IconData icon) =>
        cards.singleWhere((card) => card.icon == icon);

    final date = cardWith(Icons.event_rounded);
    final time = cardWith(Icons.schedule_rounded);
    final priority = cardWith(Icons.flag_rounded);

    expect(date.color, parseKindColor('date', surface));
    expect(time.color, parseKindColor('time', surface));
    expect(priority.color, parseKindColor('priority', surface));
    expect({date.color, time.color, priority.color}, hasLength(3));
  });

  testWidgets('a start phrase becomes one start card with its date and time', (
    tester,
  ) async {
    final repo = await buildRepo(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    await type(tester, 'Write report start tomorrow 9am');

    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final iso =
        '${tomorrow.year.toString().padLeft(4, '0')}-'
        '${tomorrow.month.toString().padLeft(2, '0')}-'
        '${tomorrow.day.toString().padLeft(2, '0')}';
    expect(find.text('Starts $iso 09:00'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ValueChip),
        matching: find.byIcon(Icons.play_circle_outline),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the cross un-reads a card but keeps the words', (tester) async {
    final repo = await buildRepo(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    const line = 'call Sam tomorrow 3pm p1';
    await type(tester, line);
    expect(find.byType(ValueChip), findsNWidgets(4));

    final dateCard = tester
        .widgetList<ValueChip>(find.byType(ValueChip))
        .firstWhere((card) => card.icon == Icons.event_rounded);
    await tester.tap(
      find.descendant(
        of: find.byWidget(dateCard),
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    await tester.pump();

    // The date card is gone, the words are untouched, and the other cards stay.
    expect(find.byType(ValueChip), findsNWidgets(3));
    expect(
      find.descendant(
        of: find.byType(ValueChip),
        matching: find.byIcon(Icons.event_rounded),
      ),
      findsNothing,
    );
    expect(find.byIcon(Icons.schedule_rounded), findsWidgets);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      line,
    );
  });

  testWidgets('a parsed project sets the picker instead of a card', (
    tester,
  ) async {
    final repo = await buildRepo(tester);
    await tester.runAsync(() => repo.createProject('Work'));
    final projects = await tester.runAsync(repo.projects);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: projects ?? const []),
        ),
      ),
    );

    await type(tester, 'call Sam tomorrow #work');

    // The picker says Work; there is no second card saying the same thing.
    expect(find.text('#Work'), findsNothing);
    expect(find.text('Work'), findsOneWidget);
    // The picker and the date card.
    expect(find.byType(ValueChip), findsNWidgets(2));
  });

  testWidgets('cards scroll sideways instead of growing the sheet', (
    tester,
  ) async {
    final repo = await buildRepo(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    await type(tester, 'call Sam tomorrow 3pm p1 @call +45m');

    final sideways = tester
        .widgetList<SingleChildScrollView>(find.byType(SingleChildScrollView))
        .where((view) => view.scrollDirection == Axis.horizontal);
    expect(sideways, isNotEmpty, reason: 'the cards are not in a rail');
  });

  testWidgets('the project picker leads the rail and is always there', (
    tester,
  ) async {
    final repo = await buildRepo(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    final railFinder = find.byWidgetPredicate(
      (widget) =>
          widget is SingleChildScrollView &&
          widget.scrollDirection == Axis.horizontal,
    );

    // No line yet: the picker is still the rail's first card.
    expect(
      find.descendant(of: railFinder, matching: find.text('Inbox')),
      findsOneWidget,
    );
  });

  testWidgets('the rail follows new cards until it is touched', (tester) async {
    final repo = await buildRepo(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    await type(tester, 'call Sam tomorrow 3pm p1 @call +45m every week');
    await tester.pumpAndSettle();

    final rail = tester
        .widgetList<SingleChildScrollView>(find.byType(SingleChildScrollView))
        .firstWhere((view) => view.scrollDirection == Axis.horizontal);
    final position = rail.controller!.position;
    expect(
      position.maxScrollExtent,
      greaterThan(0),
      reason: 'nothing overflowed',
    );
    expect(
      position.pixels,
      greaterThan(0),
      reason: 'the newest card is hidden',
    );
  });

  testWidgets('a scroll the person made is never overridden', (tester) async {
    final repo = await buildRepo(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    final railFinder = find.byWidgetPredicate(
      (widget) =>
          widget is SingleChildScrollView &&
          widget.scrollDirection == Axis.horizontal,
    );
    await type(tester, 'call Sam tomorrow 3pm p1 @call +45m');
    await tester.pumpAndSettle();

    // Scroll back towards the first card: from here the rail is the person's.
    await tester.drag(railFinder, const Offset(160, 0));
    await tester.pumpAndSettle();
    final position = tester
        .widget<SingleChildScrollView>(railFinder)
        .controller!
        .position;
    final leftAt = position.pixels;

    await type(
      tester,
      'call Sam tomorrow 3pm p1 @call +45m every week review the draft',
    );
    await tester.pumpAndSettle();

    expect(position.pixels, leftAt, reason: 'the rail moved under the person');
  });

  testWidgets('a picked date reads the same ISO date as a typed one', (
    tester,
  ) async {
    final repo = await buildRepo(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final card = tester
        .widgetList<ValueChip>(find.byType(ValueChip))
        .firstWhere((card) => card.icon == Icons.event_rounded);
    expect(card.label, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
  });

  testWidgets('a line with nothing recognisable says so', (tester) async {
    final repo = await buildRepo(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    await type(tester, 'something without a date');

    expect(
      find.textContaining('No date, repeat or project understood yet'),
      findsOneWidget,
    );
  });

  testWidgets('the controls are there beside the input', (tester) async {
    final repo = await buildRepo(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    // The properties are icons, named by their tooltips; the project is a chip.
    for (final label in [
      'Date',
      'Time',
      'Duration',
      'Repeat',
      'Priority',
      'Parent',
    ]) {
      expect(
        find.byTooltip(label),
        findsOneWidget,
        reason: 'the $label control is missing',
      );
    }
    expect(find.text('Inbox'), findsOneWidget);
  });

  testWidgets('the Repeat control opens the granular repeat sheet', (
    tester,
  ) async {
    final repo = await buildRepo(tester);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewTaskSheet(repo: repo, projects: const []),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Repeat'));
    await tester.pumpAndSettle();

    expect(find.text('Repeat ends'), findsOneWidget);
    expect(find.text('Reminder'), findsOneWidget);
    expect(find.text('Time'), findsWidgets);
  });

  testWidgets(
    'a started-from-parent composer fills the parent chip and project',
    (tester) async {
      final repo = await buildRepo(tester);
      late Task parent;
      await tester.runAsync(() async {
        parent = await repo.createTask('Mow the lawn');
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NewTaskSheet(
              repo: repo,
              projects: const [],
              initialParent: parent,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Mow the lawn'), findsOneWidget);
      expect(find.text('Inbox'), findsOneWidget);
    },
  );
}
