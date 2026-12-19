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
import 'package:food_app/services/delivery/driver_client_tracking_flow.dart';
import 'package:food_app/services/delivery/driver_client_tracking_pause_state.dart';
import 'package:food_app/services/delivery/driver_live_tracking_preferences.dart';
import 'package:food_app/services/location/location_permission_handler.dart';
import 'package:food_app/utils/map_marker_assets.dart';

class _RouteSnap {
  final LatLng point;

  /// Segment spans `route[segmentIndex]` → `route[segmentIndex + 1]`.
  final int segmentIndex;

  /// Interpolation on that segment (0–1).
  final double t;

  const _RouteSnap({
    required this.point,
    required this.segmentIndex,
    required this.t,
  });
}

/// Which destination pin to show on the map.
enum OrderMapDestinationKind { customer, store }

class OrderMapPage extends ConsumerStatefulWidget {
  final String address;
  final String title;
  final double? latitude; // ✅ Pre-resolved coordinates (skip geocoding)
  final double? longitude; // ✅ Pre-resolved coordinates (skip geocoding)
  final int? orderId;
  final int? driverId;
  final OrderMapDestinationKind destinationKind;

  const OrderMapPage({
    super.key,
    required this.address,
    required this.title,
    this.latitude,
    this.longitude,
    this.orderId,
    this.driverId,
    this.destinationKind = OrderMapDestinationKind.customer,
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
  bool _locationRequestInProgress = false;
  int _googleMapGeneration = 0;
  bool _mapSurfaceLost = false;

  // Route info
  Set<Polyline> _polylines = {};

  /// Last overview polyline from Directions API (roads only — no stitched GPS).
  List<LatLng> _decodedRoadPoints = [];
  String? _routeDistance;
  String? _routeDuration;
  bool _hasRoute = false;
  DateTime? _lastRouteRefreshAt;
  LatLng? _lastRouteOrigin;
  double _driverHeading = 0;
  bool _hasDriverHeading = false;
  bool _isFollowingDriver = true;

  /// Throttle jittery GPS: only move nav camera when we actually moved / turned.
  LatLng? _lastNavCameraAnchor;
  double? _lastAppliedNavBearingDeg;

  static const double _navCameraIdleMinMoveM = 14;
  static const double _navCameraIdleMinTurnDeg = 12;
  static const double _navMovingMinSpeedMps = 1.15;

  final Set<Marker> _markers = {};
  final LocationPermissionHandler _permissionHandler =
      LocationPermissionHandler();
  BitmapDescriptor? _driverMarkerIcon;
  BitmapDescriptor? _destinationMarkerIcon;

  static const int _routeRefreshSeconds = 25;
  static const double _routeRefreshMeters = 60;

  // ─── App Colors ──────────────────────────────────────────────────────────────
  static const Color _yellow = Color(0xFFCFC000);
  static const Color _black = Color(0xFF000000);
  static const Color _routeColor = Color(0xFF1565C0); // professional route blue
  static const double _walkingConnectorDashMetersMin = 3.5;
  static const double _directNearbyRouteMeters = 120;

  /// Dotted connector (driver ↔ road, road ↔ destination) — Google Maps style.
  static final List<PatternItem> _routeWalkingConnectorPattern = <PatternItem>[
    PatternItem.dash(24),
    PatternItem.gap(14),
  ];

  void _showRouteUnavailableMessage() {
    if (!mounted) return;
    final String message = 'order_map.route_failed_opening_maps'.tr();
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
      unawaited(_requestLocationAndInit());
    });
  }

  Future<void> _activateTrackingForThisOrder() async {
    final orderId = widget.orderId;
    final driverId = widget.driverId;
    if (orderId == null || driverId == null) return;
    if (!await DriverLiveTrackingPreferences.canShareWithClient()) return;

    await DriverClientTrackingFlow.onDeliveryAction(
      context,
      ref: ref,
      orderId: orderId,
      driverId: driverId,
      bypassDebounce: true,
    );
  }

  Future<void> _maybeStartClientTrackingAndRemind() async {
    if (!mounted) return;
    await DriverClientTrackingFlow.onDeliveryAction(
      context,
      ref: ref,
      orderId: widget.orderId,
      driverId: widget.driverId,
      bypassDebounce: true,
    );
  }

  @override
  void dispose() {
    _liveLocationSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _mapController?.dispose();
    super.dispose();
  }

  // ✅ Exactly like google_maps_picker: re-check when user returns from settings
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // Opening Google Maps, or leaving the app, drops the Android map surface.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _mapSurfaceLost = true;
    }

    if (state == AppLifecycleState.resumed &&
        (_mapSurfaceLost || _isWaitingForGPS)) {
      // Rebuild map after Google Maps / settings — avoids EGL_BAD_ACCESS
      // black screen on Android.
      _mapSurfaceLost = false;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        if (_locationRequestInProgress) return;
        setState(() {
          _googleMapGeneration++;
          _mapController = null;
        });
        await Future<void>.delayed(const Duration(milliseconds: 150));
        if (!mounted) return;
        if (_isWaitingForGPS) {
          await _checkAndFetchLocation();
          return;
        }
        if (_myLocation != null) {
          _applyNavigationCameraIfNeeded(forceUpdate: true, immediate: true);
        } else {
          _fitCamera();
        }
      });
    }
  }

  /// After returning from GPS settings — directions need foreground location only.
  Future<void> _checkAndFetchLocation() async {
    if (!mounted || _permissionHandler.isPermissionFlowInProgress) return;

    final result = await _permissionHandler.resumeAfterGpsSettings(context);
    _isWaitingForGPS = false;

    if (result == LocationPermissionResult.granted && mounted) {
      await _applyDriverLocationUpdate(fetchRoute: true, fitCamera: true);
    }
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
        _applyNavigationCameraIfNeeded(forceUpdate: true, immediate: true);
      }
    }
  }

  // ─── Main init: map uses foreground location; client tracking is optional ───
  Future<void> _requestLocationAndInit() async {
    final wasGpsDisabled = !await Geolocator.isLocationServiceEnabled();
    if (mounted) {
      setState(() {
        _isLoading = true;
        _isWaitingForGPS = wasGpsDisabled;
      });
    }
    if (!mounted || _locationRequestInProgress) return;

    final markersReady = _ensureMarkerIconsReady();

    _locationRequestInProgress = true;
    final LocationPermissionResult result;
    try {
      result = widget.destinationKind == OrderMapDestinationKind.customer
          ? await _permissionHandler.requestDriverTrackingLocationAccess(
              context,
            )
          : await _permissionHandler.requestLocationAccess(context);
    } finally {
      _locationRequestInProgress = false;
    }

    if (result == LocationPermissionResult.serviceDisabled) {
      _isWaitingForGPS = false;
      await markersReady;
      if (!mounted) return;
      final dest = await _resolveDestination();
      if (dest == null) {
        _hasGeocodingError = true;
      } else {
        _destination = dest;
        _setDestinationMarker(dest);
      }
      if (mounted) setState(() => _isLoading = false);
      _scheduleInitialCamera(null);
      return;
    }

    _isWaitingForGPS = false;
    final destFuture = _resolveDestination();
    final driverFuture = result == LocationPermissionResult.granted
        ? _resolveDriverLocationQuick()
        : Future<LatLng?>.value(null);
    await markersReady;
    if (!mounted) return;

    final dest = await destFuture;
    final driverPos = await driverFuture;

    if (dest == null) {
      _hasGeocodingError = true;
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    _destination = dest;
    _myLocation = driverPos;
    _setDestinationMarker(dest);

    if (driverPos != null) {
      _driverHeading = _bearingBetween(driverPos, dest);
      _hasDriverHeading = true;
      _updateDriverMarker(driverPos);
      _startLiveLocationUpdates();
    }

    if (mounted) setState(() => _isLoading = false);
    _scheduleInitialCamera(driverPos);

    if (driverPos != null) {
      unawaited(_fetchRouteInBackground(driverPos, dest));
    }
    if (widget.destinationKind == OrderMapDestinationKind.customer) {
      unawaited(_maybeStartClientTrackingAndRemind());
    }
    // Store directions do not need client live tracking because the store
    // cannot track the driver. Keep this here if store tracking is needed later.
    // if (widget.destinationKind == OrderMapDestinationKind.store) {
    //   unawaited(_maybeStartClientTrackingAndRemind());
    // }
  }

  Future<LatLng?> _resolveDestination() async {
    if (widget.hasCoordinates) {
      return LatLng(widget.latitude!, widget.longitude!);
    }
    return _geocodeAddress(widget.address);
  }

  /// Last known position first (instant), then fresh GPS with a short cap.
  Future<LatLng?> _resolveDriverLocationQuick() async {
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        return LatLng(last.latitude, last.longitude);
      }
    } catch (_) {}

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 4),
        ),
      );
      return LatLng(pos.latitude, pos.longitude);
    } catch (_) {
      return null;
    }
  }

  void _scheduleInitialCamera(LatLng? driverPos) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (driverPos != null) {
        _applyNavigationCameraIfNeeded(forceUpdate: true, immediate: true);
      } else {
        _fitCamera();
      }
    });
  }

  Future<void> _fetchRouteInBackground(
    LatLng origin,
    LatLng destination,
  ) async {
    final routeOk = await _fetchRoute(origin, destination);
    if (!mounted) return;
    setState(() {});
    if (!routeOk) {
      _showRouteUnavailableMessage();
    }
    if (_isFollowingDriver && _myLocation != null) {
      _applyNavigationCameraIfNeeded(forceUpdate: true, immediate: true);
    }
  }

  // ─── Geocoding ─────────────────────────────────────────────────────────────
  Future<LatLng?> _geocodeAddress(String address) async {
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/geocode/json'
        '?address=${Uri.encodeComponent(address)}'
        '&key=${GoogleMapsConfig.apiKey}',
      );
      final response = await http.get(
        url,
        headers: GoogleMapsConfig.httpHeaders,
      ).timeout(const Duration(seconds: 10));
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
      } else {}
    } catch (_) {}
    return null;
  }

  // ─── My location button — exactly like google_maps_picker._getCurrentLocation
  Future<void> _onMyLocationPressed() async {
    if (_locationRequestInProgress) return;

    final wasGpsDisabled = !await Geolocator.isLocationServiceEnabled();
    if (mounted) {
      setState(() => _isWaitingForGPS = wasGpsDisabled);
    }
    if (!mounted) return;

    _locationRequestInProgress = true;
    final LocationPermissionResult result;
    try {
      result = widget.destinationKind == OrderMapDestinationKind.customer
          ? await _permissionHandler.requestDriverTrackingLocationAccess(
              context,
            )
          : await _permissionHandler.requestLocationAccess(context);
    } finally {
      _locationRequestInProgress = false;
    }

    if (result == LocationPermissionResult.serviceDisabled) {
      return;
    }
    if (result != LocationPermissionResult.granted) {
      _isWaitingForGPS = false;
      return;
    }

    _isWaitingForGPS = false;
    await _applyDriverLocationUpdate(fetchRoute: true, fitCamera: false);
    if (!mounted) return;
    setState(() {});
    _isFollowingDriver = true;
    _applyNavigationCameraIfNeeded(forceUpdate: true, immediate: true);
  }

  void _startLiveLocationUpdates() {
    _liveLocationSub?.cancel();

    final orderId = widget.orderId;
    final tracker = ref.read(trackingControllerProvider.notifier);
    if (orderId != null && tracker.isTrackingOrder(orderId)) {
      _liveLocationSub = tracker.positionUpdates.listen(_handlePositionUpdate);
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
    final dest = _destination;

    final bool movingQuickly =
        pos.speed.isFinite && pos.speed >= _navMovingMinSpeedMps;

    double? targetHeading;
    if (dest != null) {
      if (!movingQuickly) {
        // Sitting still / walking slowly: bearing = direction to destination (stable).
        _driverHeading = _bearingBetween(current, dest);
        _hasDriverHeading = true;
      } else if (pos.heading.isFinite && pos.heading >= 0) {
        targetHeading = _normalizeBearing(pos.heading);
        _driverHeading = _smoothBearing(
          current: _driverHeading,
          target: targetHeading,
          maxStepDegrees: 22,
        );
        _hasDriverHeading = true;
      } else if (previous != null) {
        targetHeading = _bearingBetween(previous, current);
        _driverHeading = _smoothBearing(
          current: _driverHeading,
          target: targetHeading,
          maxStepDegrees: 22,
        );
        _hasDriverHeading = true;
      }
    }

    _myLocation = current;
    _updateDriverMarker(current);

    if (_destination != null && _shouldRefreshRoute(current)) {
      unawaited(_refreshRouteForPosition(current));
    } else if (_hasRoute && _decodedRoadPoints.length >= 2 && dest != null) {
      _rebuildRoutePolylines(driver: current, destination: dest);
    }

    if (_isFollowingDriver) {
      _applyNavigationCameraIfNeeded(forceUpdate: false);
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
        distanceFilter: 8,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
      );
    }

    return AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 8,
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
    final quick = await _resolveDriverLocationQuick();
    if (quick != null) return quick;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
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
        icon:
            _driverMarkerIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        anchor: const Offset(0.5, 0.5),
        flat: true,
        rotation: _hasDriverHeading ? _driverHeading : 0,
        zIndex: 2,
      ),
    );
  }

  void _setDestinationMarker(LatLng destination) {
    _markers.removeWhere((m) => m.markerId.value == 'destination');
    final isStore = widget.destinationKind == OrderMapDestinationKind.store;
    _markers.add(
      Marker(
        markerId: const MarkerId('destination'),
        position: destination,
        infoWindow: InfoWindow(title: widget.title, snippet: widget.address),
        icon:
            _destinationMarkerIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
        anchor: isStore ? const Offset(0.5, 0.5) : const Offset(0.5, 0.92),
        flat: false,
        zIndex: 1,
      ),
    );
  }

  Future<void> _ensureMarkerIconsReady() async {
    if (_driverMarkerIcon != null && _destinationMarkerIcon != null) {
      return;
    }
    try {
      final isStore = widget.destinationKind == OrderMapDestinationKind.store;
      final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio;
      final results = await Future.wait([
        MapMarkerAssets.loadDriverNavigationBadge(
          logicalSize: 46,
          devicePixelRatio: dpr,
        ),
        MapMarkerAssets.load(
          isStore ? MapMarkerAssets.distance : MapMarkerAssets.personPin,
          logicalSize: isStore ? 64 : 68,
          tint: isStore ? _black : MapMarkerAssets.clientRed,
          devicePixelRatio: dpr,
        ),
      ]);
      _driverMarkerIcon = results[0];
      _destinationMarkerIcon = results[1];
      if (!mounted) return;
      if (_destination != null) _setDestinationMarker(_destination!);
      if (_myLocation != null) _updateDriverMarker(_myLocation!);
    } catch (_) {}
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

  double _navigationBearing() {
    if (_myLocation == null) return 0;
    if (_hasDriverHeading) return _driverHeading;
    if (_destination != null) {
      return _bearingBetween(_myLocation!, _destination!);
    }
    return 0;
  }

  double _bearingDeltaDegrees(double bearingA, double bearingB) {
    final a = _normalizeBearing(bearingA);
    final b = _normalizeBearing(bearingB);
    return (((b - a) + 540) % 360) - 180;
  }

  CameraPosition? _navigationCameraPosition() {
    if (_myLocation == null) return null;
    final bearing = _navigationBearing();
    return CameraPosition(
      target: _projectForward(_myLocation!, bearing, 75),
      zoom: 17,
      tilt: 55,
      bearing: bearing,
    );
  }

  /// Navigation camera: when idle, move only after real movement / turn — not on GPS jitter.
  void _applyNavigationCameraIfNeeded({
    required bool forceUpdate,
    bool immediate = false,
  }) {
    final position = _navigationCameraPosition();
    if (!_isFollowingDriver || _mapController == null || position == null) {
      return;
    }

    if (!forceUpdate && !immediate) {
      final anchor = _lastNavCameraAnchor;
      final lastBear = _lastAppliedNavBearingDeg;
      if (anchor != null && lastBear != null && _myLocation != null) {
        final moved = _metersBetween(anchor, _myLocation!);
        final turn = _bearingDeltaDegrees(lastBear, position.bearing).abs();
        if (moved < _navCameraIdleMinMoveM && turn < _navCameraIdleMinTurnDeg) {
          return;
        }
      }
    }

    final update = CameraUpdate.newCameraPosition(position);
    if (immediate) {
      _mapController!.moveCamera(update);
    } else {
      _mapController!.animateCamera(update);
    }

    _lastNavCameraAnchor = _myLocation;
    _lastAppliedNavBearingDeg = position.bearing;
  }

  double _metersBetween(LatLng a, LatLng b) {
    return Geolocator.distanceBetween(
      a.latitude,
      a.longitude,
      b.latitude,
      b.longitude,
    );
  }

  List<double> _routeCumulativeMeters(List<LatLng> route) {
    final cum = <double>[0];
    for (var i = 1; i < route.length; i++) {
      cum.add(cum.last + _metersBetween(route[i - 1], route[i]));
    }
    return cum;
  }

  double _snapPathMeters(List<LatLng> route, List<double> cum, _RouteSnap s) {
    final i = s.segmentIndex;
    if (route.length < 2 || i >= route.length - 1) {
      return cum.last;
    }
    final segEdge = cum[i + 1] - cum[i];
    return cum[i] + s.t.clamp(0.0, 1.0) * segEdge;
  }

  /// Local flat projection for closest-point math (fine for neighbourhood scale).
  ({double x, double y}) _lngLatPlane(LatLng p, double lonScale) =>
      (x: p.longitude * lonScale, y: p.latitude);

  ({LatLng point, double t}) _nearestOnSegment(LatLng a, LatLng b, LatLng p) {
    final latRefDeg = (a.latitude + b.latitude + p.latitude) / 3;
    final k = math.cos(latRefDeg * math.pi / 180);
    final pa = _lngLatPlane(a, k);
    final pb = _lngLatPlane(b, k);
    final pp = _lngLatPlane(p, k);
    final abx = pb.x - pa.x;
    final aby = pb.y - pa.y;
    final apx = pp.x - pa.x;
    final apy = pp.y - pa.y;
    final abLen2 = abx * abx + aby * aby;
    final double t = abLen2 < 1e-14
        ? 0.0
        : (((apx * abx + apy * aby) / abLen2).clamp(0.0, 1.0));
    final lat = pa.y + t * aby;
    final lng = (pa.x + t * abx) / k;
    return (point: LatLng(lat, lng), t: t);
  }

  _RouteSnap _closestSnapOnRoute(LatLng p, List<LatLng> route) {
    if (route.isEmpty) {
      return _RouteSnap(point: p, segmentIndex: 0, t: 0);
    }
    if (route.length == 1) {
      return _RouteSnap(point: route.first, segmentIndex: 0, t: 0);
    }

    LatLng best = route.first;
    var bestDist = double.infinity;
    var segI = 0;
    var bestT = 0.0;

    for (var i = 0; i < route.length - 1; i++) {
      final proj = _nearestOnSegment(route[i], route[i + 1], p);
      final d = _metersBetween(proj.point, p);
      if (d < bestDist) {
        bestDist = d;
        best = proj.point;
        segI = i;
        bestT = proj.t;
      }
    }

    return _RouteSnap(point: best, segmentIndex: segI, t: bestT);
  }

  List<LatLng> _sliceRoadAlongRoute(
    List<LatLng> route,
    _RouteSnap start,
    _RouteSnap end,
  ) {
    final points = <LatLng>[start.point];

    if (start.segmentIndex == end.segmentIndex) {
      if (_metersBetween(start.point, end.point) >=
          _walkingConnectorDashMetersMin) {
        points.add(end.point);
      }
      return points;
    }

    for (var idx = start.segmentIndex + 1; idx <= end.segmentIndex; idx++) {
      points.add(route[idx]);
    }

    if (_metersBetween(points.last, end.point) >
        _walkingConnectorDashMetersMin) {
      points.add(end.point);
    } else {
      points[points.length - 1] = end.point;
    }

    return points;
  }

  /// Roads-only middle segment + dashed off-road tails (Maps-like).
  void _rebuildRoutePolylines({
    required LatLng driver,
    required LatLng destination,
  }) {
    if (_metersBetween(driver, destination) <= _directNearbyRouteMeters) {
      _polylines = {
        Polyline(
          polylineId: const PolylineId('route_nearby_direct'),
          points: [driver, destination],
          patterns: _routeWalkingConnectorPattern,
          color: _routeColor.withOpacity(0.9),
          width: 7,
          geodesic: false,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          zIndex: 4,
        ),
      };
      return;
    }

    final route = _decodedRoadPoints;
    final polylines = <Polyline>{};

    if (route.length < 2 || !mounted) {
      _polylines = {};
      return;
    }

    final snapD = _closestSnapOnRoute(driver, route);
    final snapC = _closestSnapOnRoute(destination, route);
    final cum = _routeCumulativeMeters(route);
    final ordD = _snapPathMeters(route, cum, snapD);
    final ordC = _snapPathMeters(route, cum, snapC);

    late final List<LatLng> roadPoints;
    if (ordD <= ordC) {
      roadPoints = _sliceRoadAlongRoute(route, snapD, snapC);
    } else {
      // If snapping lands on overlapping/nearby road segments, avoid drawing the
      // whole overview polyline because it creates a large visual loop.
      roadPoints = _sliceRoadAlongRoute(route, snapC, snapD).reversed.toList();
    }

    polylines.add(
      Polyline(
        polylineId: const PolylineId('route_mid_road'),
        points: roadPoints,
        color: _routeColor,
        width: 6,
        geodesic: false,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
        zIndex: 4,
      ),
    );

    if (_metersBetween(driver, snapD.point) >= _walkingConnectorDashMetersMin) {
      polylines.add(
        Polyline(
          polylineId: const PolylineId('route_connector_driver'),
          points: [driver, snapD.point],
          patterns: _routeWalkingConnectorPattern,
          color: _routeColor.withOpacity(0.85),
          width: 7,
          geodesic: false,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          zIndex: 3,
        ),
      );
    }

    if (_metersBetween(snapC.point, destination) >=
        _walkingConnectorDashMetersMin) {
      polylines.add(
        Polyline(
          polylineId: const PolylineId('route_connector_dest'),
          points: [snapC.point, destination],
          patterns: _routeWalkingConnectorPattern,
          color: _routeColor.withOpacity(0.85),
          width: 7,
          geodesic: false,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          zIndex: 3,
        ),
      );
    }

    _polylines = polylines;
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
      final response = await http.get(
        url,
        headers: GoogleMapsConfig.httpHeaders,
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        _decodedRoadPoints = [];
        return false;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['status'] != 'OK') {
        _decodedRoadPoints = [];
        return false;
      }

      final routes = data['routes'] as List;
      if (routes.isEmpty) {
        _decodedRoadPoints = [];
        return false;
      }

      final route = routes[0] as Map<String, dynamic>;
      final leg = (route['legs'] as List)[0] as Map<String, dynamic>;

      _routeDistance = leg['distance']['text'] as String?;
      _routeDuration = leg['duration']['text'] as String?;

      final encodedPolyline = route['overview_polyline']['points'] as String;
      final decoded = _decodePolyline(encodedPolyline);
      if (decoded.length < 2) {
        _decodedRoadPoints = [];
        return false;
      }

      _decodedRoadPoints = decoded;
      _rebuildRoutePolylines(driver: origin, destination: destination);

      _hasRoute = true;
      return true;
    } catch (_) {
      _decodedRoadPoints = [];
      _polylines = {};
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
    final query = Uri.encodeComponent(widget.address);
    if (Platform.isIOS) {
      final app = Uri.parse('comgooglemaps://?q=$query');
      try {
        if (await canLaunchUrl(app)) {
          await launchUrl(app, mode: LaunchMode.externalApplication);
          return;
        }
      } catch (_) {}
    }
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$query',
    );
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  /// Fallback: opens external Google Maps with origin→destination driving route.
  /// Use only on explicit user action.
  void _openExternalGoogleMapsWithRoute(LatLng origin, LatLng destination) {
    unawaited(
      _launchGoogleMapsDirections(
        origin: '${origin.latitude},${origin.longitude}',
        destination: '${destination.latitude},${destination.longitude}',
      ),
    );
  }

  /// Opens Google Maps driving directions. Only called on explicit user tap.
  Future<void> _launchGoogleMapsDirections({
    String? origin,
    required String destination,
  }) async {
    final web = Uri.parse(
      origin != null
          ? 'https://www.google.com/maps/dir/?api=1&origin=$origin&destination=$destination&travelmode=driving'
          : 'https://www.google.com/maps/dir/?api=1&destination=$destination&travelmode=driving',
    );
    if (Platform.isIOS) {
      final app = Uri.parse(
        origin != null
            ? 'comgooglemaps://?saddr=$origin&daddr=$destination&directionsmode=driving'
            : 'comgooglemaps://?daddr=$destination&directionsmode=driving',
      );
      try {
        if (await canLaunchUrl(app)) {
          await launchUrl(app, mode: LaunchMode.externalApplication);
          return;
        }
      } catch (_) {}
    }
    try {
      await launchUrl(web, mode: LaunchMode.externalApplication);
    } catch (_) {
      await _openInGoogleMapsBrowser();
    }
  }

  /// Opens Google Maps for turn-by-turn navigation on iOS and Android.
  /// Only called on explicit user tap.
  Future<void> _launchExternalNavigation() async {
    if (widget.destinationKind == OrderMapDestinationKind.customer) {
      await DriverClientTrackingFlow.onDeliveryAction(
        context,
        ref: ref,
        orderId: widget.orderId,
        driverId: widget.driverId,
        bypassDebounce: true,
      );
      if (await DriverClientTrackingPauseState.isPausedByUser()) {
        return;
      }
    }

    if (_destination == null) return;
    final lat = _destination!.latitude;
    final lng = _destination!.longitude;
    final String? origin = _myLocation != null
        ? '${_myLocation!.latitude},${_myLocation!.longitude}'
        : null;

    if (!Platform.isIOS) {
      final deepLink = Uri.parse('google.navigation:q=$lat,$lng&mode=d');
      final webFallback = Uri.parse(
        origin != null
            ? 'https://www.google.com/maps/dir/?api=1&origin=$origin&destination=$lat,$lng&travelmode=driving'
            : 'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
      );
      try {
        if (await canLaunchUrl(deepLink)) {
          await launchUrl(deepLink, mode: LaunchMode.externalApplication);
        } else {
          await launchUrl(webFallback, mode: LaunchMode.externalApplication);
        }
      } catch (_) {
        await _openInGoogleMapsBrowser();
      }
      return;
    }

    await _launchGoogleMapsDirections(
      origin: origin,
      destination: '$lat,$lng',
    );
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
                key: ValueKey(
                  'order_map_${widget.orderId ?? widget.hashCode}_$_googleMapGeneration',
                ),
                initialCameraPosition:
                    _navigationCameraPosition() ??
                    CameraPosition(target: _destination!, zoom: 14),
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
                    _applyNavigationCameraIfNeeded(
                      forceUpdate: true,
                      immediate: true,
                    );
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
                'order_map.start_navigation'.tr(),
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
                  'order_map.open_in_browser'.tr(),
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
