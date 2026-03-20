import 'dart:convert';
import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:food_app/config/google_maps_config.dart';
import 'package:food_app/services/location/location_permission_handler.dart';

class OrderMapPage extends StatefulWidget {
  final String address;
  final String title;
  final double? latitude; // ✅ Pre-resolved coordinates (skip geocoding)
  final double? longitude; // ✅ Pre-resolved coordinates (skip geocoding)

  const OrderMapPage({
    super.key,
    required this.address,
    required this.title,
    this.latitude,
    this.longitude,
  });

  /// Whether the caller provided GPS coordinates
  bool get hasCoordinates => latitude != null && longitude != null;

  @override
  State<OrderMapPage> createState() => _OrderMapPageState();
}

class _OrderMapPageState extends State<OrderMapPage>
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

  final Set<Marker> _markers = {};
  final LocationPermissionHandler _permissionHandler =
      LocationPermissionHandler();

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
      _requestLocationAndInit();
    });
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

    if (state == AppLifecycleState.resumed && _isWaitingForGPS) {
      _checkAndFetchLocation();
    }
  }

  /// Same pattern as google_maps_picker._checkAndFetchLocation
  Future<void> _checkAndFetchLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();

    if (serviceEnabled && mounted) {
      _isWaitingForGPS = false;

      // GPS is now on — fetch driver position
      final pos = await _fetchGPS();

      if (pos != null && mounted) {
        _myLocation = pos;
        _updateDriverMarker(pos);
        _startLiveLocationUpdates();

        // Draw the route now that we have both points
        if (_destination != null) {
          final routeOk = await _fetchRoute(pos, _destination!);
          if (!routeOk && mounted) {
            _showRouteUnavailableMessage();
          }
        }

        if (mounted) setState(() {});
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
    final result = await _permissionHandler.requestLocationAccess(context);

    LatLng? driverPos;

    if (result != LocationPermissionResult.granted) {
      // ✅ Keep _isWaitingForGPS = true so we can auto-fetch when they return
      // Exactly like google_maps_picker: just return from GPS part, but still
      // proceed to show the destination on the map
    } else {
      // ✅ Permission granted — fetch GPS
      _isWaitingForGPS = false;
      driverPos = await _fetchGPS();
      _startLiveLocationUpdates();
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
    _markers.add(
      Marker(
        markerId: const MarkerId('destination'),
        position: dest,
        infoWindow: InfoWindow(title: widget.title, snippet: widget.address),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
      ),
    );

    // Build driver marker + draw route (only if we got GPS)
    if (driverPos != null) {
      _updateDriverMarker(driverPos);

      // ✅ Step 4: Try in-app route via Directions API
      final routeOk = await _fetchRoute(driverPos, dest);

      // ✅ Step 5: If Directions API failed, keep user in-app and show a message
      if (!routeOk && mounted) {
        _showRouteUnavailableMessage();
      }
    }

    if (mounted) setState(() => _isLoading = false);

    WidgetsBinding.instance.addPostFrameCallback((_) => _fitCamera());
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
        debugPrint('[OrderMapPage] Geocode status: ${data['status']}');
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
        debugPrint('[OrderMapPage] Geocode error: ${data['error_message']}');
      } else {
        debugPrint('[OrderMapPage] Geocode HTTP: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('[OrderMapPage] Geocode exception: $e');
    }
    return null;
  }

  // ─── My location button — exactly like google_maps_picker._getCurrentLocation
  Future<void> _onMyLocationPressed() async {
    setState(() => _isWaitingForGPS = true);

    final result = await _permissionHandler.requestLocationAccess(context);

    if (result != LocationPermissionResult.granted) {
      // User denied or went to settings — keep _isWaitingForGPS = true
      // so didChangeAppLifecycleState can auto-retry when they return
      return;
    }

    // Permission granted — fetch GPS
    _isWaitingForGPS = false;
    final pos = await _fetchGPS();

    if (pos != null && mounted) {
      _myLocation = pos;
      _updateDriverMarker(pos);
      _startLiveLocationUpdates();

      // Fetch / refresh the directions route
      if (_destination != null) {
        final routeOk = await _fetchRoute(pos, _destination!);
        if (!routeOk && mounted) {
          _showRouteUnavailableMessage();
        }
      }

      setState(() {});

      // Animate to driver location (same as picker)
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(pos, 16));
    }
  }

  void _startLiveLocationUpdates() {
    _liveLocationSub?.cancel();

    _liveLocationSub =
        Geolocator.getPositionStream(
          locationSettings: _buildLiveMapSettings(),
        ).listen((pos) async {
          if (!mounted) return;

          final current = LatLng(pos.latitude, pos.longitude);
          _myLocation = current;
          _updateDriverMarker(current);

          if (_destination != null && _shouldRefreshRoute(current)) {
            final routeOk = await _fetchRoute(current, _destination!);
            if (routeOk) {
              _lastRouteRefreshAt = DateTime.now();
              _lastRouteOrigin = current;
            }
          }

          if (mounted) setState(() {});
        });
  }

  LocationSettings _buildLiveMapSettings() {
    if (Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 3,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
      );
    }

    return AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 3,
      intervalDuration: const Duration(seconds: 5),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Driver map is active',
        notificationText: 'Updating your location for navigation',
        enableWakeLock: true,
      ),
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
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ),
    );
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
        debugPrint('[OrderMapPage] Directions HTTP: ${response.statusCode}');
        return false;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      debugPrint('[OrderMapPage] Directions status: ${data['status']}');
      if (data['status'] != 'OK') {
        debugPrint('[OrderMapPage] Directions error: ${data['error_message']}');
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
    } catch (e) {
      debugPrint('[OrderMapPage] Directions exception: $e');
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
                myLocationEnabled: true,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                mapToolbarEnabled: false,
                onMapCreated: (controller) {
                  _mapController = controller;
                  _fitCamera();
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
