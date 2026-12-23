import 'dart:io' show Platform;

import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';

/// Reports whether this device has camera QR and NFC scanning capabilities.
final class ScanningCapabilities {
  final bool Function() _cameraAvailable;
  final Future<bool> Function() _nfcAvailable;

  const ScanningCapabilities({
    bool Function()? cameraAvailable,
    Future<bool> Function()? nfcAvailable,
  }) : _cameraAvailable = cameraAvailable ?? _defaultCameraAvailable,
       _nfcAvailable = nfcAvailable ?? _defaultNfcAvailable;

  bool get isCameraAvailable => _cameraAvailable();

  Future<bool> isNfcAvailable() => _nfcAvailable();

  static bool _defaultCameraAvailable() => Platform.isAndroid || Platform.isIOS;

  static Future<bool> _defaultNfcAvailable() async {
    if (!Platform.isAndroid && !Platform.isIOS) return false;
    try {
      final availability = await FlutterNfcKit.nfcAvailability;
      return availability == NFCAvailability.available;
    } on Exception {
      return false;
    }
  }
}
