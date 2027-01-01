import 'pwa_install.dart';

InstallPlatform get installPlatform => InstallPlatform.standalone;
bool get installReaderReady => false;
bool get installHelpAvailable => false;
bool get installAutoEligible => false;
bool get canPromptInstall => false;
double installSafeInset(String side) => 0;
void Function() listenForInstallChanges(void Function() listener) => () {};
Future<bool> markInstallPresented({
  required bool manual,
  required bool Function() canPresent,
}) async => false;
void recordInstallDismissal() {}
Future<String> promptNativeInstall() async => 'unavailable';
