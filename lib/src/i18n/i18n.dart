// The message layer. Everything here is a port of the OpenTodo web app's
// localization (`web/src/lib/i18n`, OpenTodo v1.17.2) and of its language
// catalogues (`web/src/locales/<code>.json`): Odot carries no localization
// suite of its own, it reuses upstream's runtime and translations.
//
// See docs/localization.md.
library;

export 'boot.dart';
export 'catalog.dart';
export 'format.dart' show messageShape;
export 'locale.dart';
export 'locales.dart';
export 'react.dart';
