import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<void> enterFullscreen() async {
  if (web.document.fullscreenElement != null) return;
  final root = web.document.documentElement;
  if (root == null || !web.document.fullscreenEnabled) {
    throw UnsupportedError('fullscreen');
  }
  await root.requestFullscreen().toDart;
}
