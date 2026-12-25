import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:food_app/config/google_maps_config.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/map_marker_assets.dart';

/// Opens the trip preview when the request has a From pin, a To pin, or both.
void openServiceRequestTripMap(
  BuildContext context,
  ServiceRequestModel request,
) {
  final from = request.hasPickupLocation
      ? LatLng(request.pickupLatitude!, request.pickupLongitude!)
      : null;
  final to = request.hasDropoffLocation
      ? LatLng(request.latitude!, request.longitude!)
      : null;
  if (from == null && to == null) return;

  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ServiceRequestTripMapPage(
        from: from,
        to: to,
        fromAddress:
            (request.pickupAddressApprox ?? request.pickupAddressFull ?? '')
                .trim(),
        toAddress: (request.addressApprox ?? request.addressFull ?? '').trim(),
      ),
    ),
  );
}

/// Preview of a service-request trip: the driver, From, and To.
/// This is not live navigation.
class ServiceRequestTripMapPage extends StatefulWidget {
  const ServiceRequestTripMapPage({
    super.key,
    this.from,
    this.to,
    this.fromAddress = '',
    this.toAddress = '',
  });

  final LatLng? from;
  final LatLng? to;
  final String fromAddress;
  final String toAddress;

  @override
  State<ServiceRequestTripMapPage> createState() =>
      _ServiceRequestTripMapPageState();
}

class _ServiceRequestTripMapPageState extends State<ServiceRequestTripMapPage>
    with WidgetsBindingObserver {
  GoogleMapController? _controller;
  int _googleMapGeneration = 0;
  bool _mapSurfaceLost = false;
  LatLng? _me;
  BitmapDescriptor? _fromIcon;
  BitmapDescriptor? _toIcon;
  BitmapDescriptor? _youIcon;
  Offset _fromAnchor = const Offset(0.5, 0.5);
  Offset _toAnchor = const Offset(0.5, 0.5);
  Offset _youAnchor = const Offset(0.5, 0.5);
  String? _iconKey;
  Set<Polyline> _polylines = {};
  int _routeGeneration = 0;

  static const double _pin = 44;
  static const Color _youToFromColor = Color(0xFF1A73E8);
  static const Color _fromToColor = Color(0xFF188038);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDriver();
    unawaited(_loadRoutes());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _mapSurfaceLost = true;
    }
    if (state == AppLifecycleState.resumed && _mapSurfaceLost) {
      _mapSurfaceLost = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _googleMapGeneration++;
          _controller = null;
        });
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureIcons();
  }

  @override
  void reassemble() {
    super.reassemble();
    _iconKey = null;
    _fromIcon = null;
    _toIcon = null;
    _youIcon = null;
    _ensureIcons();
  }

  Future<void> _ensureIcons() async {
    final fromLabel = srTr('from_location', 'From');
    final toLabel = srTr('to_location', 'To');
    final youLabel = srTr('you_are_here', 'You');
    final key = 'color-bubble|$fromLabel|$toLabel|$youLabel';
    if (_iconKey == key) return;
    _iconKey = key;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final direction = Directionality.of(context);
    final fromIcon = await _paintPinMarker(
      color: const Color(0xFF188038),
      label: fromLabel,
      iconAsset: MapMarkerAssets.distance,
      devicePixelRatio: dpr,
      textDirection: direction,
    );
    final toIcon = await _paintPinMarker(
      color: AppColors.primary,
      label: toLabel,
      iconAsset: MapMarkerAssets.personPin,
      devicePixelRatio: dpr,
      textDirection: direction,
    );
    final youIcon = await _paintPinMarker(
      color: MapMarkerAssets.driverBadgeBlue,
      label: youLabel,
      iconAsset: MapMarkerAssets.navigation,
      devicePixelRatio: dpr,
      textDirection: direction,
    );
    if (!mounted || _iconKey != key) return;
    setState(() {
      _fromIcon = fromIcon.bitmap;
      _toIcon = toIcon.bitmap;
      _youIcon = youIcon.bitmap;
      _fromAnchor = fromIcon.anchor;
      _toAnchor = toIcon.anchor;
      _youAnchor = youIcon.anchor;
    });
  }

  Future<({BitmapDescriptor bitmap, Offset anchor})> _paintPinMarker({
    required Color color,
    required String label,
    required String iconAsset,
    required double devicePixelRatio,
    required TextDirection textDirection,
  }) async {
    const bubbleH = 30.0;
    const tailH = 8.0;
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
      textDirection: textDirection,
      maxLines: 1,
    )..layout();
    final bubbleW = math.max(text.width + 22, 54.0);
    final width = math.max(bubbleW, _pin + 8);
    final height = bubbleH + tailH + _pin;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(devicePixelRatio);

    final bubble = RRect.fromRectAndRadius(
      Rect.fromLTWH((width - bubbleW) / 2, 0, bubbleW, bubbleH),
      const Radius.circular(8),
    );
    canvas.drawRRect(
      bubble.shift(const Offset(0, 1.5)),
      Paint()
        ..color = const Color(0x33000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawRRect(bubble, Paint()..color = color);
    final tipX = width / 2;
    canvas.drawPath(
      Path()
        ..moveTo(tipX - 7, bubbleH - 1)
        ..lineTo(tipX + 7, bubbleH - 1)
        ..lineTo(tipX, bubbleH + tailH)
        ..close(),
      Paint()..color = color,
    );
    text.paint(
      canvas,
      Offset((width - text.width) / 2, (bubbleH - text.height) / 2),
    );
    text.dispose();

    final center = Offset(width / 2, bubbleH + tailH + _pin / 2);
    final radius = _pin * 0.38;
    canvas.drawCircle(
      center.translate(0, 1.5),
      radius + 2.5,
      Paint()..color = const Color(0x22000000),
    );
    canvas.drawCircle(
      center,
      radius + 2.5,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(center, radius, Paint()..color = color);

    final icon = await _decodeMarkerAsset(iconAsset);
    final iconSize = radius * 1.28;
    canvas.drawImageRect(
      icon,
      Rect.fromLTWH(0, 0, icon.width.toDouble(), icon.height.toDouble()),
      Rect.fromCenter(center: center, width: iconSize, height: iconSize),
      Paint()
        ..filterQuality = FilterQuality.high
        ..colorFilter = const ColorFilter.mode(Colors.white, BlendMode.srcIn),
    );
    icon.dispose();

    final image = await recorder.endRecording().toImage(
      (width * devicePixelRatio).ceil(),
      (height * devicePixelRatio).ceil(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return (
      bitmap: BitmapDescriptor.bytes(
        bytes!.buffer.asUint8List(),
        imagePixelRatio: devicePixelRatio,
        width: width,
        height: height,
      ),
      anchor: Offset(0.5, center.dy / height),
    );
  }

  Future<ui.Image> _decodeMarkerAsset(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    final src = frame.image;
    final byteData = await src.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) return src;
    final pixels = byteData.buffer.asUint8List();
    for (var i = 0; i < pixels.length; i += 4) {
      if (pixels[i] <= 48 && pixels[i + 1] <= 48 && pixels[i + 2] <= 48) {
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
    src.dispose();
    return completer.future;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  LatLng get _initialTarget => widget.from ?? widget.to ?? const LatLng(0, 0);

  Future<void> _loadDriver() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      final granted = permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
      if (!granted) return;

      final last = await Geolocator.getLastKnownPosition();
      if (last != null && mounted) {
        setState(() => _me = LatLng(last.latitude, last.longitude));
        await _fit();
        unawaited(_loadRoutes());
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      if (!mounted) return;
      setState(() => _me = LatLng(pos.latitude, pos.longitude));
      await _fit();
      unawaited(_loadRoutes());
    } catch (_) {}
  }

  List<LatLng> get _points => [
        if (widget.from != null) widget.from!,
        if (widget.to != null) widget.to!,
        if (_me != null) _me!,
      ];

  LatLngBounds _bounds(List<LatLng> points) {
    var minLat = points.first.latitude;
    var maxLat = minLat;
    var minLng = points.first.longitude;
    var maxLng = minLng;
    for (final point in points) {
      if (point.latitude < minLat) minLat = point.latitude;
      if (point.latitude > maxLat) maxLat = point.latitude;
      if (point.longitude < minLng) minLng = point.longitude;
      if (point.longitude > maxLng) maxLng = point.longitude;
    }
    const pad = 0.004;
    if ((maxLat - minLat).abs() < pad) {
      minLat -= pad;
      maxLat += pad;
    }
    if ((maxLng - minLng).abs() < pad) {
      minLng -= pad;
      maxLng += pad;
    }
    return LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
  }

  Future<void> _zoomTo(LatLng point) async {
    final controller = _controller;
    if (controller == null || !mounted) return;
    try {
      await controller.animateCamera(CameraUpdate.newLatLngZoom(point, 17));
    } catch (_) {}
  }

  Future<void> _fit() async {
    final controller = _controller;
    final points = _points;
    if (controller == null || points.isEmpty || !mounted) return;
    try {
      if (points.length == 1) {
        await controller.animateCamera(
          CameraUpdate.newLatLngZoom(points.first, 15),
        );
        return;
      }
        await controller.animateCamera(
          CameraUpdate.newLatLngBounds(_bounds(points), 110),
        );
    } catch (_) {
      await Future<void>.delayed(const Duration(milliseconds: 280));
      if (!mounted || _controller == null) return;
      try {
        final again = _points;
        if (again.length < 2) return;
        await _controller!.animateCamera(
          CameraUpdate.newLatLngBounds(_bounds(again), 110),
        );
      } catch (_) {}
    }
  }

  /// Road lines on this map: You → From, then From → To.
  /// Each leg has its own color. A missing pin skips that leg.
  Future<void> _loadRoutes() async {
    final generation = ++_routeGeneration;
    final me = _me;
    final from = widget.from;
    final to = widget.to;
    final legs = <({String id, LatLng origin, LatLng destination, Color color})>[];

    if (me != null && from != null) {
      legs.add((
        id: 'you_to_from',
        origin: me,
        destination: from,
        color: _youToFromColor,
      ));
    }
    if (from != null && to != null) {
      legs.add((
        id: 'from_to',
        origin: from,
        destination: to,
        color: _fromToColor,
      ));
    } else if (me != null && to != null) {
      legs.add((
        id: 'you_to_to',
        origin: me,
        destination: to,
        color: _youToFromColor,
      ));
    }

    if (legs.isEmpty) {
      if (!mounted || generation != _routeGeneration) return;
      setState(() => _polylines = {});
      return;
    }

    final drawn = await Future.wait(legs.map(_roadLine));
    if (!mounted || generation != _routeGeneration) return;
    setState(() {
      _polylines = {
        for (var i = 0; i < legs.length; i++)
          Polyline(
            polylineId: PolylineId(legs[i].id),
            points: drawn[i],
            color: legs[i].color,
            width: 6,
            geodesic: false,
            jointType: JointType.round,
            startCap: Cap.roundCap,
            endCap: Cap.roundCap,
            zIndex: 3,
          ),
      };
    });
  }

  Future<List<LatLng>> _roadLine(
    ({String id, LatLng origin, LatLng destination, Color color}) leg,
  ) async {
    final fallback = [leg.origin, leg.destination];
    try {
      if (!GoogleMapsConfig.isConfigured) return fallback;
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/directions/json'
        '?origin=${leg.origin.latitude},${leg.origin.longitude}'
        '&destination=${leg.destination.latitude},${leg.destination.longitude}'
        '&mode=driving'
        '&key=${GoogleMapsConfig.apiKey}',
      );
      final response = await http
          .get(url, headers: GoogleMapsConfig.httpHeaders)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return fallback;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['status'] != 'OK') return fallback;
      final routes = data['routes'] as List;
      if (routes.isEmpty) return fallback;
      final route = routes[0] as Map<String, dynamic>;
      final encoded = route['overview_polyline']?['points']?.toString() ?? '';
      final decoded = _decodePolyline(encoded);
      if (decoded.length < 2) return fallback;
      return decoded;
    } catch (_) {
      return fallback;
    }
  }

  List<LatLng> _decodePolyline(String encoded) {
    final points = <LatLng>[];
    var index = 0;
    var lat = 0;
    var lng = 0;
    while (index < encoded.length) {
      var shift = 0;
      var result = 0;
      int b;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      points.add(LatLng(lat / 1e5, lng / 1e5));
    }
    return points;
  }

  Set<Marker> get _markers {
    return {
      if (widget.from != null)
        Marker(
          markerId: const MarkerId('from'),
          position: widget.from!,
          anchor: _fromAnchor,
          icon: _fromIcon ??
              BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueGreen,
              ),
          infoWindow: InfoWindow.noText,
        ),
      if (widget.to != null)
        Marker(
          markerId: const MarkerId('to'),
          position: widget.to!,
          anchor: _toAnchor,
          icon: _toIcon ??
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: InfoWindow.noText,
        ),
      if (_me != null)
        Marker(
          markerId: const MarkerId('me'),
          position: _me!,
          anchor: _youAnchor,
          icon: _youIcon ??
              BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueAzure,
              ),
          infoWindow: InfoWindow.noText,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.appBar,
        foregroundColor: AppColors.onAppBar,
        elevation: 0,
        title: Text(
          srTr('trip_map_title', 'The trip'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Stack(
        children: [
          GoogleMap(
            key: ValueKey('trip_map_$_googleMapGeneration'),
            initialCameraPosition: CameraPosition(
              target: _initialTarget,
              zoom: 13,
            ),
            markers: _markers,
            polylines: _polylines,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            onMapCreated: (controller) {
              _controller = controller;
              _fit();
            },
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: _TripLegend(
                fromAddress: widget.fromAddress,
                toAddress: widget.toAddress,
                showYou: _me != null,
                showFrom: widget.from != null,
                showTo: widget.to != null,
                onZoomYou: _me == null ? null : () => _zoomTo(_me!),
                onZoomFrom:
                    widget.from == null ? null : () => _zoomTo(widget.from!),
                onZoomTo: widget.to == null ? null : () => _zoomTo(widget.to!),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TripLegend extends StatelessWidget {
  const _TripLegend({
    required this.fromAddress,
    required this.toAddress,
    required this.showYou,
    required this.showFrom,
    required this.showTo,
    this.onZoomYou,
    this.onZoomFrom,
    this.onZoomTo,
  });

  final String fromAddress;
  final String toAddress;
  final bool showYou;
  final bool showFrom;
  final bool showTo;
  final VoidCallback? onZoomYou;
  final VoidCallback? onZoomFrom;
  final VoidCallback? onZoomTo;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 6,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showYou)
              _LegendRow(
                color: const Color(0xFF1A73E8),
                label: srTr('you_are_here', 'You'),
                onZoom: onZoomYou,
              ),
            if (showFrom)
              _LegendRow(
                color: const Color(0xFF188038),
                label: srTr('from_location', 'From'),
                detail: fromAddress,
                onZoom: onZoomFrom,
              ),
            if (showTo)
              _LegendRow(
                color: AppColors.primary,
                label: srTr('to_location', 'To'),
                detail: toAddress,
                onZoom: onZoomTo,
              ),
          ],
        ),
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    this.detail,
    this.onZoom,
  });

  final Color color;
  final String label;
  final String? detail;
  final VoidCallback? onZoom;

  @override
  Widget build(BuildContext context) {
    final text = detail?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(top: 3),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 36,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          if (text.isNotEmpty)
            Expanded(
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            )
          else
            const Spacer(),
          if (onZoom != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              tooltip: label,
              onPressed: onZoom,
              icon: Icon(Icons.center_focus_strong, size: 20, color: color),
            ),
        ],
      ),
    );
  }
}
