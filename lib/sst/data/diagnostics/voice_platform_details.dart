import 'package:flutter/services.dart';

({String code, Object? details})? voicePlatformDetails(Object error) =>
    error is PlatformException
    ? (code: error.code, details: error.details)
    : null;
