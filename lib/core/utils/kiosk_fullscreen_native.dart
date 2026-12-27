import 'package:flutter/services.dart';

Future<void> enterFullscreen() =>
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
