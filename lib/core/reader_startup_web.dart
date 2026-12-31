import 'dart:js_interop';
import 'dart:js_interop_unsafe';

bool _reported = false;

bool get isReaderStartupPending =>
    !_reported && globalContext.has('reportMushafStartup');

void reportReaderStartup({required bool painted}) {
  if (!isReaderStartupPending) return;
  final report = globalContext['reportMushafStartup'] as JSFunction;
  _reported = true;
  report.callAsFunction(null, painted.toJS);
}
