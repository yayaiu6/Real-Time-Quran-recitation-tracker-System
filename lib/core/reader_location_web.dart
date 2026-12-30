import 'dart:js_interop';

@JS('history.replaceState')
external void _replaceBrowserLocation(
  JSAny? state,
  JSString unused,
  JSString url,
);

void updateReaderLocation(int page) {
  final url = Uri.base;
  if (url.queryParameters['page'] == '$page') return;
  _replaceBrowserLocation(
    null,
    ''.toJS,
    url
        .replace(queryParameters: {...url.queryParameters, 'page': '$page'})
        .toString()
        .toJS,
  );
}
