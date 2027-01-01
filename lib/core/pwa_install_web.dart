import 'dart:js_interop';

import 'pwa_install.dart';

@JS('quranInstall')
external _InstallBridge? get _bridge;

@JS('window.addEventListener')
external void _addEventListener(String event, JSFunction callback);

@JS('window.removeEventListener')
external void _removeEventListener(String event, JSFunction callback);

extension type _InstallBridge(JSObject _) implements JSObject {
  external String get platform;
  external bool get ready;
  external bool get helpAvailable;
  external bool get autoEligible;
  external bool get canPrompt;
  external double safeInset(String side);
  external JSFunction subscribe(JSFunction listener);
  external JSPromise<JSBoolean> markPresented(
    bool manual,
    JSFunction canPresent,
  );
  external void recordDismissal();
  external JSPromise<JSString> promptNative();
}

InstallPlatform get installPlatform {
  final platform = _bridge?.platform;
  return InstallPlatform.values.firstWhere(
    (value) => value.name == platform,
    orElse: () => InstallPlatform.unknown,
  );
}

bool get installReaderReady => _bridge?.ready ?? false;
bool get installHelpAvailable => _bridge?.helpAvailable ?? false;
bool get installAutoEligible => _bridge?.autoEligible ?? false;
bool get canPromptInstall => _bridge?.canPrompt ?? false;
double installSafeInset(String side) => _bridge?.safeInset(side) ?? 0;

void Function() listenForInstallChanges(void Function() listener) {
  const readyEvent = 'quran-install-bridge-ready';
  final callback = listener.toJS;
  JSFunction? unsubscribe;
  void connect() {
    unsubscribe = _bridge?.subscribe(callback);
    listener();
  }

  final onReady = ((JSAny? _) => connect()).toJS;
  if (_bridge == null) {
    _addEventListener(readyEvent, onReady);
  } else {
    connect();
  }
  return () {
    _removeEventListener(readyEvent, onReady);
    unsubscribe?.callAsFunction();
  };
}

Future<bool> markInstallPresented({
  required bool manual,
  required bool Function() canPresent,
}) async {
  final promise = _bridge?.markPresented(manual, canPresent.toJS);
  return promise != null && (await promise.toDart).toDart;
}

void recordInstallDismissal() => _bridge?.recordDismissal();

Future<String> promptNativeInstall() async {
  final result = _bridge?.promptNative();
  return result == null ? 'unavailable' : (await result.toDart).toDart;
}
