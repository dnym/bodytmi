import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('org.bodytmi.app/shared-file');

/// Takes the file another app opened or shared with BodyTMI, once; null
/// when there is none. Tests replace it.
Future<Uint8List?> Function() takeSharedFile = () async {
  if (!Platform.isAndroid) return null;
  return _channel.invokeMethod<Uint8List>('take');
};

/// Counts files arriving while the app is already running.
final sharedFileArrived = ValueNotifier<int>(0);

var _listening = false;

/// Starts forwarding Android's "a file arrived" calls to
/// [sharedFileArrived].
void listenForSharedFiles() {
  if (_listening || kIsWeb || !Platform.isAndroid) return;
  _listening = true;
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'available') {
      sharedFileArrived.value++;
    }
  });
}
