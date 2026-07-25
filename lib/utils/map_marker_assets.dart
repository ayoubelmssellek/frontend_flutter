import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:food_app/theme/app_colors.dart';

/// Shared map marker PNGs (Google Fonts 96px exports in [assets/images/]).
abstract final class MapMarkerAssets {
  static const String navigation =
      'assets/images/navigation_96dp_E3E3E3_FILL0_wght400_GRAD0_opsz48.png';
  static const String personPin =
      'assets/images/person_pin_circle_96dp_E3E3E3_FILL0_wght400_GRAD0_opsz48.png';
  static const String distance =
      'assets/images/distance_96dp_E3E3E3_FILL0_wght400_GRAD0_opsz48.png';
  static const String mopedPackage =
      'assets/images/moped_package_96dp_E3E3E3_FILL0_wght400_GRAD0_opsz48.png';

  static const Color brandYellow = AppColors.primary;
  static const Color clientRed = Color(0xFFC62828);

  /// Lighter than route polyline blue (#1565C0) so the driver pin stays visible.
  static const Color driverBadgeBlue = Color(0xFF42A5F5);

  static final Map<String, BitmapDescriptor> _cache = {};

  /// Smaller driver pin: white navigation arrow inside a blue circle.
  static Future<BitmapDescriptor> loadDriverNavigationBadge({
    double logicalSize = 46,
    double? devicePixelRatio,
  }) async {
    final cacheKey = 'driver_nav_badge|$logicalSize|${devicePixelRatio ?? 0}';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final dpr =
        devicePixelRatio ??
        ui.PlatformDispatcher.instance.views.first.devicePixelRatio;
    final int size = (logicalSize * dpr).round();
    final center = Offset(size / 2, size / 2);
    final badgeRadius = size * 0.38;

    final navSrc = await _decodeAsset(navigation);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    canvas.drawCircle(
      center,
      badgeRadius + (1.8 * dpr),
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(center, badgeRadius, Paint()..color = driverBadgeBlue);

    final iconSize = badgeRadius * 1.28;
    final iconRect = Rect.fromCenter(
      center: center,
      width: iconSize,
      height: iconSize,
    );
    canvas.drawImageRect(
      navSrc,
      Rect.fromLTWH(0, 0, navSrc.width.toDouble(), navSrc.height.toDouble()),
      iconRect,
      Paint()
        ..filterQuality = FilterQuality.high
        ..colorFilter = const ColorFilter.mode(Colors.white, BlendMode.srcIn),
    );
    navSrc.dispose();

    final image = await recorder.endRecording().toImage(size, size);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) throw Exception('toByteData returned null');

    final descriptor = BitmapDescriptor.bytes(
      byteData.buffer.asUint8List(),
      imagePixelRatio: dpr,
      width: logicalSize,
      height: logicalSize,
    );
    _cache[cacheKey] = descriptor;
    return descriptor;
  }

  static Future<BitmapDescriptor> load(
    String assetPath, {
    required double logicalSize,
    Color? tint,
    double? devicePixelRatio,
  }) async {
    final cacheKey = '$assetPath|$logicalSize|${tint?.toARGB32() ?? 0}';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final dpr =
        devicePixelRatio ??
        ui.PlatformDispatcher.instance.views.first.devicePixelRatio;
    final pixelSize = (logicalSize * dpr).round();

    final src = await _decodeAsset(assetPath);

    late final ui.Image output;
    if (src.width >= 72) {
      output = await _renderTinted(src, outputSize: pixelSize, tint: tint);
    } else {
      final renderSize = (pixelSize * 2).round();
      final hiRes = await _renderTinted(
        src,
        outputSize: renderSize,
        tint: tint,
      );
      src.dispose();
      output = await _downscale(hiRes, pixelSize);
      hiRes.dispose();
    }
    src.dispose();

    final byteData = await output.toByteData(format: ui.ImageByteFormat.png);
    output.dispose();
    if (byteData == null) throw Exception('toByteData returned null');

    final descriptor = BitmapDescriptor.bytes(
      byteData.buffer.asUint8List(),
      imagePixelRatio: dpr,
      width: logicalSize,
      height: logicalSize,
    );
    _cache[cacheKey] = descriptor;
    return descriptor;
  }

  static Future<ui.Image> _decodeAsset(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    return _knockOutDarkBackground(frame.image);
  }

  static Future<ui.Image> _renderTinted(
    ui.Image src, {
    required int outputSize,
    Color? tint,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final dst = Rect.fromLTWH(
      0,
      0,
      outputSize.toDouble(),
      outputSize.toDouble(),
    );
    final paint = Paint()..filterQuality = FilterQuality.high;
    if (tint != null) {
      paint.colorFilter = ColorFilter.mode(tint, BlendMode.srcIn);
    }
    canvas.drawImageRect(
      src,
      Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
      dst,
      paint,
    );
    return recorder.endRecording().toImage(outputSize, outputSize);
  }

  static Future<ui.Image> _downscale(
    ui.Image src,
    int width, {
    int? height,
  }) async {
    final h = height ?? width;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      src,
      Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
      Rect.fromLTWH(0, 0, width.toDouble(), h.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    return recorder.endRecording().toImage(width, h);
  }

  static Future<ui.Image> _knockOutDarkBackground(
    ui.Image src, {
    int threshold = 48,
  }) async {
    final byteData = await src.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) return src;

    final pixels = Uint8List.fromList(byteData.buffer.asUint8List());
    for (var i = 0; i < pixels.length; i += 4) {
      if (pixels[i] <= threshold &&
          pixels[i + 1] <= threshold &&
          pixels[i + 2] <= threshold) {
        pixels[i + 3] = 0;
      }
    }

    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      src.width,
      src.height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }
}
