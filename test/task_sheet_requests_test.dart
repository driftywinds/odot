import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/task_sheet_app.dart';

void main() {
  test('a new row owns the window even during an older refresh', () async {
    final requests = TaskSheetRequests();
    final refreshing = Completer<void>();
    final resumed = Completer<void>();
    final events = <String>[];
    Future<void> finish(int row) => requests.finish(
      row,
      release: () async => events.add('release $row'),
      refresh: () async {
        if (row == 1) {
          refreshing.complete();
          await resumed.future;
        }
      },
      close: () async => events.add('close $row'),
    );
    expect(requests.started, isFalse);
    final first = requests.begin();
    final saving = finish(first);
    await refreshing.future;
    final second = requests.begin();
    resumed.complete();
    await saving;
    await finish(first);
    expect(events, ['release 1']);
    await finish(second);
    expect(events, ['release 1', 'release 2', 'close 2']);
  });
}
