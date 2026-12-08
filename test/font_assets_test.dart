import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// The bundled typeface, checked as files: a missing or truncated font makes
/// Flutter fall back to the platform font without any error, which is invisible
/// until someone notices the app looks wrong.
///
/// The app ships Allo's variable font so the three sliders in Settings can move
/// its axes; there are no static weights beside it except the Oblique, which the
/// variable font cannot provide.
void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();

  test('the variable font is declared and exists', () {
    expect(pubspec, contains('family: Allo'));
    expect(pubspec, contains('assets/fonts/AlloVariable.ttf'));
    final file = File('assets/fonts/AlloVariable.ttf');
    expect(file.existsSync(), isTrue, reason: 'the variable font is missing');
    final head = file.readAsBytesSync().sublist(0, 4);
    final isTrueType =
        head[0] == 0 && head[1] == 1 && head[2] == 0 && head[3] == 0;
    final isOtto = String.fromCharCodes(head) == 'OTTO';
    expect(isTrueType || isOtto, isTrue, reason: 'not an OpenType file');
    expect(file.lengthSync(), greaterThan(1024 * 1024));
  });

  test('the italic face stays a static file', () {
    expect(pubspec, contains('assets/fonts/Allo-Oblique.otf'));
    expect(pubspec, contains('style: italic'));
    expect(File('assets/fonts/Allo-Oblique.otf').existsSync(), isTrue);
  });

  test('every declared font asset exists', () {
    final declared = RegExp(r'- asset: (assets/fonts/[\w.\-]+\.(?:otf|ttf))')
        .allMatches(pubspec)
        .map((m) => m.group(1)!)
        .toList();
    expect(declared, isNotEmpty);
    for (final path in declared) {
      expect(
        File(path).existsSync(),
        isTrue,
        reason: '$path is declared but missing',
      );
      expect(File(path).lengthSync(), greaterThan(50 * 1024));
    }
  });

  test('the variable font carries the three axes the sliders move', () {
    final axes = _axes('assets/fonts/AlloVariable.ttf');
    expect(axes.keys, containsAll(<String>['wght', 'ROND', 'opsz']));
    final wght = axes['wght']!;
    final rond = axes['ROND']!;
    final opsz = axes['opsz']!;
    expect(wght.$1, 100);
    expect(wght.$2, 900);
    expect(wght.$3, 400);
    expect(rond.$3, 50, reason: 'the default must be the old friendly drawing');
    expect(opsz.$3, 14);
  });

  test('Allo 1.2.4 covers Cyrillic, so Russian can be offered later', () {
    final codes = _codepoints('assets/fonts/AlloVariable.ttf');
    for (var c = 0x410; c <= 0x44F; c++) {
      expect(
        codes,
        contains(c),
        reason: 'basic Cyrillic U+${c.toRadixString(16)}',
      );
    }
    expect(codes, contains(0x401)); // Ё
    expect(codes, contains(0x451)); // ё
    // Still no CJK: the font decision for Chinese is unchanged.
    expect(codes.any((c) => c >= 0x4E00 && c <= 0x9FFF), isFalse);
  });

  test('the licence travels with the files', () {
    final licence = File('assets/fonts/OFL.txt').readAsStringSync();
    expect(licence, contains('SIL OPEN FONT LICENSE'));
  });
}

/// `fvar` axes: tag → (min, max, default).
Map<String, (int, int, int)> _axes(String path) {
  final bytes = File(path).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final fvar = _tables(path, data, bytes)['fvar'];
  expect(fvar, isNotNull, reason: '$path is not a variable font');
  final offset = data.getUint16(fvar! + 4);
  final axisCount = data.getUint16(fvar + 8);
  final axisSize = data.getUint16(fvar + 10);
  final out = <String, (int, int, int)>{};
  for (var i = 0; i < axisCount; i++) {
    final at = fvar + offset + i * axisSize;
    final tag = String.fromCharCodes(bytes.sublist(at, at + 4));
    final min = data.getInt32(at + 4) >> 16;
    final def = data.getInt32(at + 8) >> 16;
    final max = data.getInt32(at + 12) >> 16;
    out[tag] = (min, max, def);
  }
  return out;
}

Map<String, int> _tables(String path, ByteData data, Uint8List bytes) {
  final tables = <String, int>{};
  final tableCount = data.getUint16(4);
  for (var i = 0; i < tableCount; i++) {
    final at = 12 + i * 16;
    final tag = String.fromCharCodes(bytes.sublist(at, at + 4));
    tables[tag] = data.getUint32(at + 8);
  }
  return tables;
}

/// Mapped codepoints of a TrueType/OpenType font, read from its `cmap`.
Set<int> _codepoints(String path) {
  final bytes = File(path).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final cmap = _tables(path, data, bytes)['cmap'];
  expect(cmap, isNotNull, reason: '$path has no cmap');
  final subtables = data.getUint16(cmap! + 2);
  var best = -1;
  var bestFormat = 0;
  for (var i = 0; i < subtables; i++) {
    final at = cmap + 4 + i * 8;
    final offset = cmap + data.getUint32(at + 4);
    final format = data.getUint16(offset);
    if (format == 12 || (format == 4 && bestFormat != 12)) {
      best = offset;
      bestFormat = format;
    }
  }
  expect(best, greaterThan(0), reason: '$path has no format 4 or 12 cmap');

  final out = <int>{};
  if (bestFormat == 12) {
    final groups = data.getUint32(best + 12);
    for (var i = 0; i < groups; i++) {
      final at = best + 16 + i * 12;
      final start = data.getUint32(at);
      final end = data.getUint32(at + 4);
      final glyph = data.getUint32(at + 8);
      if (glyph == 0) continue;
      for (var c = start; c <= end; c++) {
        out.add(c);
      }
    }
    return out;
  }

  final segs = data.getUint16(best + 6) ~/ 2;
  final ends = best + 14;
  final starts = ends + segs * 2 + 2;
  final deltas = starts + segs * 2;
  final rangeOffsets = deltas + segs * 2;
  for (var s = 0; s < segs; s++) {
    final end = data.getUint16(ends + s * 2);
    final start = data.getUint16(starts + s * 2);
    final delta = data.getInt16(deltas + s * 2);
    final rangeOffset = data.getUint16(rangeOffsets + s * 2);
    for (var c = start; c <= end && c != 0xFFFF; c++) {
      int glyph;
      if (rangeOffset == 0) {
        glyph = (c + delta) & 0xFFFF;
      } else {
        final at = rangeOffsets + s * 2 + rangeOffset + (c - start) * 2;
        if (at + 1 >= bytes.length) continue;
        glyph = data.getUint16(at);
        if (glyph != 0) glyph = (glyph + delta) & 0xFFFF;
      }
      if (glyph != 0) out.add(c);
    }
  }
  return out;
}
