import 'pwa_install.dart';

InstallPlatform get installPlatform => InstallPlatform.standalone;
bool get installReaderReady => false;
bool get installHelpAvailable => false;
bool get installAutoEligible => false;
bool get canPromptInstall => false;
double installSafeInset(String side) => 0;
void Function() listenForInstallChanges(void Function() listener) => () {};
void markInstallPresented() {}
Future<String> promptNativeInstall() async => 'unavailable';
