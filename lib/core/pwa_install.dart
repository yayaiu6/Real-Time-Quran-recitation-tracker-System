export 'pwa_install_stub.dart'
    if (dart.library.js_interop) 'pwa_install_web.dart';

enum InstallPlatform {
  standalone,
  iphone,
  ipad,
  appleBrowser,
  appleEmbedded,
  android,
  desktop,
  embedded,
  unknown;

  bool get isApple =>
      this == iphone ||
      this == ipad ||
      this == appleBrowser ||
      this == appleEmbedded;
}
