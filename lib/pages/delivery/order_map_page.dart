import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:io' show Platform;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:food_app/config/google_maps_config.dart';
import 'package:food_app/providers/tracking_provider.dart';
import 'package:food_app/services/location/location_permission_handler.dart';

class OrderMapPage extends ConsumerStatefulWidget {
  final String address;
  final String title;
  final double? latitude; // ✅ Pre-resolved coordinates (skip geocoding)
  final double? longitude; // ✅ Pre-resolved coordinates (skip geocoding)
  final int? orderId;
  final int? driverId;

  const OrderMapPage({
    super.key,
    required this.address,
    required this.title,
    this.latitude,
    this.longitude,
    this.orderId,
    this.driverId,
  });

  /// Whether the caller provided GPS coordinates
  bool get hasCoordinates => latitude != null && longitude != null;

  @override
  ConsumerState<OrderMapPage> createState() => _OrderMapPageState();
}

class _OrderMapPageState extends ConsumerState<OrderMapPage>
    with WidgetsBindingObserver {
  GoogleMapController? _mapController;
  StreamSubscription<Position>? _liveLocationSub;

  LatLng? _destination;
  LatLng? _myLocation;

  bool _isLoading = true;
  bool _hasGeocodingError = false;
  bool _isWaitingForGPS = false;

  // Route info
  Set<Polyline> _polylines = {};
  String? _routeDistance;
  String? _routeDuration;
  bool _hasRoute = false;
  DateTime? _lastRouteRefreshAt;
  LatLng? _lastRouteOrigin;
  double _driverHeading = 0;
  bool _hasDriverHeading = false;
  bool _isFollowingDriver = true;

  final Set<Marker> _markers = {};
  final LocationPermissionHandler _permissionHandler =
      LocationPermissionHandler();
  BitmapDescriptor? _driverMarkerIcon;
  BitmapDescriptor? _destinationMarkerIcon;
  List<BitmapDescriptor> _driverPulseFrames = [];
  int _driverPulseFrame = 0;
  Timer? _pulseTimer;

  static const int _routeRefreshSeconds = 25;
  static const double _routeRefreshMeters = 60;

  // ─── App Colors ──────────────────────────────────────────────────────────────
  static const Color _yellow = Color(0xFFCFC000);
  static const Color _black = Color(0xFF000000);
  static const Color _routeColor = Color(0xFF1565C0); // professional route blue

  void _showRouteUnavailableMessage() {
    if (!mounted) return;
    final String message = Platform.isIOS
        ? 'order_map.route_failed_opening_apple_maps'.tr()
        : 'order_map.route_failed_opening_maps'.tr();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // ✅ Use addPostFrameCallback exactly like google_maps_picker
    // so the widget tree & context are fully ready before showing dialogs
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_prepareMarkerIcons());
      unawaited(_bootstrapMap());
    });
  }

  Future<void> _bootstrapMap() async {
    await _activateTrackingForThisOrder();
    await _requestLocationAndInit();
  }

  Future<void> _activateTrackingForThisOrder() async {
    final orderId = widget.orderId;
    final driverId = widget.driverId;
    if (orderId == null || driverId == null) return;

    await ref.read(trackingControllerProvider.notifier).switchActiveTrackingToOrder(
      orderId: orderId,
      driverId: driverId,
      clearRemoteForOthers: true,
    );
  }

  @override
  void dispose() {
    _pulseTimer?.cancel();
    _liveLocationSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _mapController?.dispose();
    super.dispose();
  }

  // ✅ Exactly like google_maps_picker: re-check when user returns from settings
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.resumed && _isWaitingForGPS) {
      _checkAndFetchLocation();
    }
  }

  /// After returning from system settings — do not re-show GPS dialog if already on.
  Future<void> _checkAndFetchLocation() async {
    if (!mounted) return;
    if (!await Geolocator.isLocationServiceEnabled()) return;

    _isWaitingForGPS = false;

    final permission = await Geolocator.checkPermission();
    final hasPermission = permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;

    if (!hasPermission) {
      final result =
          await _permissionHandler.requestDriverTrackingLocationAccess(context);
      if (result != LocationPermissionResult.granted || !mounted) {
        return;
      }
    } else {
      await _activateTrackingForThisOrder();
    }

    await _applyDriverLocationUpdate(fetchRoute: true, fitCamera: true);
  }

  Future<void> _applyDriverLocationUpdate({
    bool fetchRoute = false,
    bool fitCamera = false,
  }) async {
    final pos = await _fetchGPS();
    if (pos == null || !mounted) return;

    _myLocation = pos;
    _updateDriverMarker(pos);
    _startLiveLocationUpdates();

    if (_destination != null) {
      if (fetchRoute) {
        final routeOk = await _fetchRoute(pos, _destination!);
        if (!routeOk && mounted) {
          _showRouteUnavailableMessage();
        }
      }
      _driverHeading = _bearingBetween(pos, _destination!);
      _hasDriverHeading = true;
    }

    if (mounted) {
      setState(() {});
      if (fitCamera) {
        _fitCamera();
      }
    }
  }

  // ─── Main init: permission → GPS → geocode → route ────────────────────────
  /// Follows the exact same pattern as google_maps_picker._getCurrentLocation
  Future<void> _requestLocationAndInit() async {
    if (mounted) setState(() => _isLoading = true);

    // ✅ Step 1: Set _isWaitingForGPS = true BEFORE requesting (same as picker)
    setState(() => _isWaitingForGPS = true);

    // ✅ Step 2: Request location permission (shows dialogs for GPS off, denied, etc.)
    final result =
        await _permissionHandler.requestDriverTrackingLocationAccess(context);

    LatLng? driverPos;

    if (result == LocationPermissionResult.serviceDisabled) {
      // User cancelled GPS or left it off — retry when app resumes.
    } else if (result != LocationPermissionResult.granted) {
      _isWaitingForGPS = false;
    } else {
      _isWaitingForGPS = false;
      await _activateTrackingForThisOrder();
      driverPos = await _fetchGPS();
      if (driverPos != null) {
        _startLiveLocationUpdates();
      }
    }

    if (!mounted) return;

    // ✅ Step 3: Resolve destination — use coordinates if provided, otherwise geocode
    LatLng? dest;
    if (widget.hasCoordinates) {
      // Coordinates sent from backend — no geocoding needed (fast + free)
      dest = LatLng(widget.latitude!, widget.longitude!);
    } else {
      // Fallback: geocode the address string (for old orders without coords)
      dest = await _geocodeAddress(widget.address);
    }

    if (!mounted) return;

    if (dest == null) {
      _hasGeocodingError = true;
      setState(() => _isLoading = false);
      return;
    }

    _destination = dest;
    _myLocation = driverPos;

    // Build destination marker
    _setDestinationMarker(dest);

    // Build driver marker + draw route (only if we got GPS)
    if (driverPos != null) {
      _driverHeading = _bearingBetween(driverPos, dest);
      _updateDriverMarker(driverPos);

      // ✅ Step 4: Try in-app route via Directions API
      final routeOk = await _fetchRoute(driverPos, dest);

      // ✅ Step 5: If Directions API failed, keep user in-app and show a message
      if (!routeOk && mounted) {
        _showRouteUnavailableMessage();
      }
    }

    if (mounted) setState(() => _isLoading = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (driverPos != null) {
        _animateDriverPerspectiveCamera();
      } else {
        _fitCamera();
      }
    });
  }

  // ─── Geocoding ─────────────────────────────────────────────────────────────
  Future<LatLng?> _geocodeAddress(String address) async {
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/geocode/json'
        '?address=${Uri.encodeComponent(address)}'
        '&key=${GoogleMapsConfig.apiKey}',
      );
      final response = await http.get(url).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;

        if (data['status'] == 'OK') {
          final results = data['results'] as List;
          if (results.isNotEmpty) {
            final loc = results[0]['geometry']['location'];
            return LatLng(
              (loc['lat'] as num).toDouble(),
              (loc['lng'] as num).toDouble(),
            );
          }
        }
      } else {
      }
    } catch (_) {
    }
    return null;
  }

  // ─── My location button — exactly like google_maps_picker._getCurrentLocation
  Future<void> _onMyLocationPressed() async {
    setState(() => _isWaitingForGPS = true);

    final result =
        await _permissionHandler.requestDriverTrackingLocationAccess(context);

    if (result == LocationPermissionResult.serviceDisabled) {
      return;
    }
    if (result != LocationPermissionResult.granted) {
      _isWaitingForGPS = false;
      return;
    }

    _isWaitingForGPS = false;
    await _activateTrackingForThisOrder();
    await _applyDriverLocationUpdate(fetchRoute: true, fitCamera: false);
    if (!mounted) return;
    setState(() {});
    _isFollowingDriver = true;
    _animateDriverPerspectiveCamera();
  }

  void _startLiveLocationUpdates() {
    _liveLocationSub?.cancel();

    final orderId = widget.orderId;
    final tracker = ref.read(trackingControllerProvider.notifier);
    if (orderId != null && tracker.isTrackingOrder(orderId)) {
      _liveLocationSub =
          tracker.positionUpdates.listen(_handlePositionUpdate);
      return;
    }

    // Fallback: in-app map only (no second foreground notification).
    _liveLocationSub = Geolocator.getPositionStream(
      locationSettings: _buildForegroundMapSettings(),
    ).listen(_handlePositionUpdate);
  }

  void _handlePositionUpdate(Position pos) {
    if (!mounted) return;

    final previous = _myLocation;
    final current = LatLng(pos.latitude, pos.longitude);
    double? targetHeading;
    if (pos.heading.isFinite && pos.heading >= 0) {
      targetHeading = _normalizeBearing(pos.heading);
    } else if (previous != null) {
      targetHeading = _bearingBetween(previous, current);
    } else if (_destination != null) {
      targetHeading = _bearingBetween(current, _destination!);
    }

    if (targetHeading != null) {
      _driverHeading = _smoothBearing(
        current: _driverHeading,
        target: targetHeading,
        maxStepDegrees: 22,
      );
      _hasDriverHeading = true;
    }

    _myLocation = current;
    _updateDriverMarker(current);

    if (_destination != null && _shouldRefreshRoute(current)) {
      unawaited(_refreshRouteForPosition(current));
    }

    if (_isFollowingDriver) {
      _animateDriverPerspectiveCamera();
    }

    if (mounted) setState(() {});
  }

  Future<void> _refreshRouteForPosition(LatLng current) async {
    if (_destination == null) return;
    final routeOk = await _fetchRoute(current, _destination!);
    if (routeOk && mounted) {
      _lastRouteRefreshAt = DateTime.now();
      _lastRouteOrigin = current;
      setState(() {});
    }
  }

  /// Map UI only while app is open — tracking service owns background + notification.
  LocationSettings _buildForegroundMapSettings() {
    if (Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 3,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
      );
    }

    return AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 3,
      intervalDuration: const Duration(seconds: 5),
    );
  }

  bool _shouldRefreshRoute(LatLng origin) {
    if (_lastRouteRefreshAt == null || _lastRouteOrigin == null) {
      return true;
    }

    final seconds = DateTime.now().difference(_lastRouteRefreshAt!).inSeconds;
    if (seconds >= _routeRefreshSeconds) {
      return true;
    }

    final movedMeters = Geolocator.distanceBetween(
      _lastRouteOrigin!.latitude,
      _lastRouteOrigin!.longitude,
      origin.latitude,
      origin.longitude,
    );

    return movedMeters >= _routeRefreshMeters;
  }

  // ─── Driver GPS ────────────────────────────────────────────────────────────
  Future<LatLng?> _fetchGPS() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 8),
      );
      return LatLng(pos.latitude, pos.longitude);
    } catch (_) {
      return null;
    }
  }

  void _updateDriverMarker(LatLng pos) {
    _markers.removeWhere((m) => m.markerId.value == 'driver');
    _markers.add(
      Marker(
        markerId: const MarkerId('driver'),
        position: pos,
        infoWindow: InfoWindow(title: 'order_map.my_location'.tr()),
        icon: _driverMarkerIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        anchor: const Offset(0.5, 0.5),
        flat: true,
        zIndex: 2,
      ),
    );
  }

  void _setDestinationMarker(LatLng destination) {
    _markers.removeWhere((m) => m.markerId.value == 'destination');
    _markers.add(
      Marker(
        markerId: const MarkerId('destination'),
        position: destination,
        infoWindow: InfoWindow(title: widget.title, snippet: widget.address),
        icon:
            _destinationMarkerIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
        anchor: const Offset(0.5, 0.5),
        zIndex: 1,
      ),
    );
  }

  Future<void> _prepareMarkerIcons() async {
    try {
      // Pre-render scale frames for a Google-like pulsing blue dot.
      _driverPulseFrames = await Future.wait([
        _buildGoogleNavMarker(1.00),
        _buildGoogleNavMarker(1.08),
        _buildGoogleNavMarker(1.16),
        _buildGoogleNavMarker(1.26),
        _buildGoogleNavMarker(1.18),
        _buildGoogleNavMarker(1.08),
      ]);

      if (_driverPulseFrames.isNotEmpty) {
        _driverMarkerIcon = _driverPulseFrames[0];
      }

      _destinationMarkerIcon = await _buildIconMarker(
        icon: Icons.location_on_rounded,
        backgroundColor: Colors.deepOrange,
      );

      if (!mounted) return;
      if (_destination != null) _setDestinationMarker(_destination!);
      if (_myLocation != null) _updateDriverMarker(_myLocation!);
      setState(() {});

      // Start pulse animation
      _pulseTimer = Timer.periodic(const Duration(milliseconds: 160), (_) {
        if (!mounted || _driverPulseFrames.isEmpty) return;
        _driverPulseFrame = (_driverPulseFrame + 1) % _driverPulseFrames.length;
        _driverMarkerIcon = _driverPulseFrames[_driverPulseFrame];
        if (_myLocation != null) {
          _updateDriverMarker(_myLocation!);
          setState(() {});
        }
      });
    } catch (e) {}
  }

  Future<BitmapDescriptor> _buildGoogleNavMarker(double scale) async {
    final double dpr =
        MediaQuery.maybeOf(context)?.devicePixelRatio ??
        ui.PlatformDispatcher.instance.views.first.devicePixelRatio;

    final double baseDotRadius = 18 * dpr;
    final double dotRadius = baseDotRadius * (0.96 + ((scale - 1.0) * 0.30));
    final double borderWidth = 4.5 * dpr;
    // Canvas large enough so the outer ring never gets clipped.
    final double canvasHalf = (dotRadius + borderWidth) * 2.6;
    final int size = (canvasHalf * 2).ceil();
    final Offset center = Offset(canvasHalf, canvasHalf);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Outer translucent pulse ring — no blur (avoids canvas rendering failures).
    final double pulseRadius = (dotRadius + borderWidth) * (1.5 + (scale - 1.0) * 1.6);
    final double pulseOpacity =
        (0.15 + (scale - 1.0) * 0.25).clamp(0.15, 0.35);
    canvas.drawCircle(
      center,
      pulseRadius,
      Paint()..color = const Color(0xFF4285F4).withOpacity(pulseOpacity),
    );

    // White border ring.
    canvas.drawCircle(
      center,
      dotRadius + borderWidth,
      Paint()..color = Colors.white,
    );

    // Blue filled dot.
    canvas.drawCircle(
      center,
      dotRadius,
      Paint()..color = const Color(0xFF4285F4),
    );

    final image = await recorder.endRecording().toImage(size, size);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) throw Exception('toByteData returned null');
    return BitmapDescriptor.fromBytes(byteData.buffer.asUint8List());
  }

  Future<BitmapDescriptor> _buildIconMarker({
    required IconData icon,
    required Color backgroundColor,
  }) async {
    final double dpr =
        MediaQuery.maybeOf(context)?.devicePixelRatio ??
        ui.PlatformDispatcher.instance.views.first.devicePixelRatio;
    final int size = (48 * dpr).round();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final center = Offset(size / 2, size / 2);

    canvas.drawCircle(
      Offset(center.dx, center.dy + (2 * dpr)),
      size * 0.25,
      Paint()..color = Colors.black.withOpacity(0.22),
    );

    canvas.drawCircle(
      center,
      size * 0.23,
      Paint()..color = backgroundColor,
    );

    canvas.drawCircle(
      center,
      size * 0.23,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2, dpr * 1.8)
        ..color = Colors.white,
    );

    final textPainter = TextPainter(textDirection: ui.TextDirection.ltr)
      ..text = TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: size * 0.22,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: Colors.white,
        ),
      )
      ..layout();

    textPainter.paint(
      canvas,
      Offset(
        center.dx - (textPainter.width / 2),
        center.dy - (textPainter.height / 2),
      ),
    );

    final image = await recorder.endRecording().toImage(size, size);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData?.buffer.asUint8List() ?? Uint8List(0);
    return BitmapDescriptor.fromBytes(bytes);
  }

  double _normalizeBearing(double value) {
    final normalized = value % 360;
    return normalized < 0 ? normalized + 360 : normalized;
  }

  double _bearingBetween(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180;
    final lat2 = to.latitude * math.pi / 180;
    final dLon = (to.longitude - from.longitude) * math.pi / 180;

    final y = math.sin(dLon) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);

    return _normalizeBearing(math.atan2(y, x) * 180 / math.pi);
  }

  LatLng _projectForward(LatLng start, double bearingDeg, double meters) {
    const earthRadius = 6378137.0;
    final bearing = bearingDeg * math.pi / 180;
    final lat1 = start.latitude * math.pi / 180;
    final lon1 = start.longitude * math.pi / 180;
    final ratio = meters / earthRadius;

    final lat2 = math.asin(
      math.sin(lat1) * math.cos(ratio) +
          math.cos(lat1) * math.sin(ratio) * math.cos(bearing),
    );
    final lon2 =
        lon1 +
        math.atan2(
          math.sin(bearing) * math.sin(ratio) * math.cos(lat1),
          math.cos(ratio) - math.sin(lat1) * math.sin(lat2),
        );

    return LatLng(lat2 * 180 / math.pi, lon2 * 180 / math.pi);
  }

  void _animateDriverPerspectiveCamera() {
    if (_mapController == null || _myLocation == null) return;

    final double fallbackBearing = _destination != null
        ? _bearingBetween(_myLocation!, _destination!)
      : 0.0;
    final double bearing =
      _hasDriverHeading ? _driverHeading : fallbackBearing;
    final target = _projectForward(_myLocation!, bearing, 75);

    _mapController!.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: target,
          zoom: 17,
          tilt: 55,
          bearing: bearing,
        ),
      ),
    );
  }

  double _smoothBearing({
    required double current,
    required double target,
    double maxStepDegrees = 20,
  }) {
    final c = _normalizeBearing(current);
    final t = _normalizeBearing(target);
    final delta = ((t - c + 540) % 360) - 180;

    if (delta.abs() <= maxStepDegrees) {
      return _normalizeBearing(t);
    }

    final stepped = c + (delta.isNegative ? -maxStepDegrees : maxStepDegrees);
    return _normalizeBearing(stepped);
  }

  // ─── Directions API + polyline ─────────────────────────────────────────────
  /// Returns `true` if the in-app route was drawn successfully.
  /// Returns `false` on any failure (API disabled, quota, network, bad response).
  Future<bool> _fetchRoute(LatLng origin, LatLng destination) async {
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/directions/json'
        '?origin=${origin.latitude},${origin.longitude}'
        '&destination=${destination.latitude},${destination.longitude}'
        '&mode=driving'
        '&key=${GoogleMapsConfig.apiKey}',
      );
      final response = await http.get(url).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        return false;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['status'] != 'OK') {
        return false;
      }

      final routes = data['routes'] as List;
      if (routes.isEmpty) return false;

      final route = routes[0] as Map<String, dynamic>;
      final leg = (route['legs'] as List)[0] as Map<String, dynamic>;

      _routeDistance = leg['distance']['text'] as String?;
      _routeDuration = leg['duration']['text'] as String?;

      final encodedPolyline = route['overview_polyline']['points'] as String;
      final points = _decodePolyline(encodedPolyline);

      _polylines = {
        Polyline(
          polylineId: const PolylineId('route'),
          points: points,
          color: _routeColor,
          width: 5,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          jointType: JointType.round,
        ),
      };

      _hasRoute = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  // ─── Google encoded polyline decoder ──────────────────────────────────────
  List<LatLng> _decodePolyline(String encoded) {
    final List<LatLng> points = [];
    int index = 0;
    final int len = encoded.length;
    int lat = 0, lng = 0;

    while (index < len) {
      int b, shift = 0, result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final int dlat = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lat += dlat;

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final int dlng = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lng += dlng;

      points.add(LatLng(lat / 1e5, lng / 1e5));
    }
    return points;
  }

  // ─── Camera ────────────────────────────────────────────────────────────────
  void _fitCamera() {
    if (_destination == null || _mapController == null) return;

    if (_myLocation != null) {
      final sw = LatLng(
        _myLocation!.latitude < _destination!.latitude
            ? _myLocation!.latitude
            : _destination!.latitude,
        _myLocation!.longitude < _destination!.longitude
            ? _myLocation!.longitude
            : _destination!.longitude,
      );
      final ne = LatLng(
        _myLocation!.latitude > _destination!.latitude
            ? _myLocation!.latitude
            : _destination!.latitude,
        _myLocation!.longitude > _destination!.longitude
            ? _myLocation!.longitude
            : _destination!.longitude,
      );
      _mapController!.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(southwest: sw, northeast: ne),
          80,
        ),
      );
    } else {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(_destination!, 15),
      );
    }
  }

  // ─── External navigation fallback ─────────────────────────────────────────
  Future<void> _openInGoogleMapsBrowser() async {
    final Uri uri = Platform.isIOS
        ? Uri.parse(
            'http://maps.apple.com/?q=${Uri.encodeComponent(widget.address)}',
          )
        : Uri.parse(
            'https://www.google.com/maps/search/?api=1'
            '&query=${Uri.encodeComponent(widget.address)}',
          );
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  /// Fallback: opens external Google Maps with origin→destination driving route.
  /// Use only on explicit user action.
  void _openExternalGoogleMapsWithRoute(LatLng origin, LatLng destination) {
    final url =
        'https://www.google.com/maps/dir/?api=1'
        '&origin=${origin.latitude},${origin.longitude}'
        '&destination=${destination.latitude},${destination.longitude}'
        '&travelmode=driving';
    final uri = Uri.parse(url);

    launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) {
      _openInGoogleMapsBrowser();
      return false;
    });
  }

  /// Opens Apple Maps on iOS or Google Maps on Android for turn-by-turn navigation.
  /// Only called on explicit user tap.
  Future<void> _launchExternalNavigation() async {
    if (_destination == null) return;
    final lat = _destination!.latitude;
    final lng = _destination!.longitude;
    final String? origin = _myLocation != null
        ? '${_myLocation!.latitude},${_myLocation!.longitude}'
        : null;

    Uri deepLink;
    final Uri webFallback = Uri.parse(
      origin != null
          ? 'https://www.google.com/maps/dir/?api=1&origin=$origin&destination=$lat,$lng&travelmode=driving'
          : 'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
    );

    if (Platform.isIOS) {
      // iOS: use Apple Maps with real driver location when available.
      deepLink = Uri.parse(
        origin != null
            ? 'http://maps.apple.com/?saddr=$origin&daddr=$lat,$lng&dirflg=d'
            : 'http://maps.apple.com/?daddr=$lat,$lng&dirflg=d',
      );
    } else {
      // Android: use Google Maps
      deepLink = Uri.parse('google.navigation:q=$lat,$lng&mode=d');
    }

    try {
      if (Platform.isIOS) {
        await launchUrl(deepLink, mode: LaunchMode.externalApplication);
      } else {
        if (await canLaunchUrl(deepLink)) {
          await launchUrl(deepLink, mode: LaunchMode.externalApplication);
        } else {
          await launchUrl(webFallback, mode: LaunchMode.externalApplication);
        }
      }
    } catch (_) {
      await _openInGoogleMapsBrowser();
    }
  }

  // ─── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7F9),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFCFC000), Color(0xFFFFD600)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title,
              style: const TextStyle(
                color: Colors.black,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              widget.address,
              style: const TextStyle(
                color: Colors.black54,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      body: _isLoading
          ? _buildLoadingState()
          : _hasGeocodingError
          ? _buildErrorState()
          : _buildMapWithRoute(),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: _yellow),
          const SizedBox(height: 16),
          Text(
            'order_map.loading'.tr(),
            style: const TextStyle(color: Colors.grey, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildMapWithRoute() {
    return Column(
      children: [
        // ── Map (takes all space above the bottom card) ──
        Expanded(
          child: Stack(
            children: [
              GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: _destination!,
                  zoom: 14,
                ),
                markers: _markers,
                polylines: _polylines,
                myLocationEnabled: false,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                mapToolbarEnabled: false,
                compassEnabled: true,
                tiltGesturesEnabled: true,
                onMapCreated: (controller) {
                  _mapController = controller;
                  if (_myLocation != null) {
                    _animateDriverPerspectiveCamera();
                  } else {
                    _fitCamera();
                  }
                },
              ),
              // My-location FAB — same behavior as google_maps_picker
              Positioned(
                bottom: 16,
                right: 16,
                child: FloatingActionButton.small(
                  heroTag: 'recenter',
                  backgroundColor: Colors.white,
                  onPressed: _onMyLocationPressed,
                  child: const Icon(
                    Icons.my_location_rounded,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],
          ),
        ),

        // ── Bottom Info Card ──
        _buildBottomCard(),
      ],
    );
  }

  Widget _buildBottomCard() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 16,
            offset: Offset(0, -4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle visual
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Route stats row (only if route was fetched)
          if (_hasRoute &&
              _routeDistance != null &&
              _routeDuration != null) ...[
            Row(
              children: [
                _statChip(
                  icon: Icons.straighten_rounded,
                  label: _routeDistance!,
                  color: _routeColor,
                ),
                const SizedBox(width: 10),
                _statChip(
                  icon: Icons.access_time_rounded,
                  label: _routeDuration!,
                  color: Colors.deepOrange,
                ),
                if (_myLocation == null) ...[
                  const SizedBox(width: 10),
                  _statChip(
                    icon: Icons.location_off_rounded,
                    label: 'order_map.no_location'.tr(),
                    color: Colors.grey,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
          ],

          // Origin → Destination row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Dot + line + dot icon column
              Column(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _myLocation != null
                          ? const Color(0xFF1565C0)
                          : Colors.grey.shade400,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: const [
                        BoxShadow(color: Colors.black26, blurRadius: 4),
                      ],
                    ),
                  ),
                  Container(width: 2, height: 28, color: Colors.grey.shade300),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.deepOrange,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: const [
                        BoxShadow(color: Colors.black26, blurRadius: 4),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              // Labels column
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _myLocation != null
                          ? 'order_map.my_location'.tr()
                          : 'order_map.location_unavailable'.tr(),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _myLocation != null ? _black : Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.address,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _black,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Navigate button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _launchExternalNavigation,
              icon: const Icon(Icons.navigation_rounded, size: 20),
              label: Text(
                Platform.isIOS
                    ? 'order_map.start_navigation_apple_maps'.tr()
                    : 'order_map.start_navigation'.tr(),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.location_off_rounded,
                size: 40,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'order_map.geocode_failed'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              widget.address,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _openInGoogleMapsBrowser,
                icon: const Icon(Icons.open_in_new),
                label: Text(
                  Platform.isIOS
                      ? 'order_map.open_in_apple_maps'.tr()
                      : 'order_map.open_in_browser'.tr(),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepOrange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
