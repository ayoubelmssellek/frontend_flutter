import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:food_app/config/feature_flags_defaults.dart';
import 'package:food_app/repositories/tracking_repository.dart';
import 'package:food_app/services/feature_flags_service.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../config/google_maps_config.dart';
import '../../providers/tracking_provider.dart';
import '../../utils/map_marker_assets.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/pages/orders/order_chat_page.dart';
import 'package:food_app/services/active_route.dart';

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (_) {
    return fallback;
  }
}

class _RouteSnap {
  final LatLng point;
  final int segmentIndex;
  final double t;

  const _RouteSnap({
    required this.point,
    required this.segmentIndex,
    required this.t,
  });
}

class DriverTrackingMapPage extends ConsumerStatefulWidget {
  final int orderId;
  final String orderLabel;
  final String? driverName;
  /// Used only as optional SMS fallback (not shown in UI). Prefer in-app chat.
  final String? driverPhone;
  final String? driverAvatar;
  final String? destinationLabel;
  final String? destinationAddress;
  final double? storeLat;
  final double? storeLng;
  final String? storeLabel;
  final double? destinationLat;
  final double? destinationLng;

  /// Assigned driver for this order — used to ignore stale/wrong Firebase nodes.
  final int? expectedDriverId;

  /// When set (e.g. service-request chat), replaces the default grocery order chat.
  final VoidCallback? onOpenChat;

  const DriverTrackingMapPage({
    super.key,
    required this.orderId,
    required this.orderLabel,
    this.expectedDriverId,
    this.driverName,
    this.driverPhone,
    this.driverAvatar,
    this.destinationLabel,
    this.destinationAddress,
    this.storeLat,
    this.storeLng,
    this.storeLabel,
    this.destinationLat,
    this.destinationLng,
    this.onOpenChat,
  });

  @override
  ConsumerState<DriverTrackingMapPage> createState() =>
      _DriverTrackingMapPageState();
}

class _DriverTrackingMapPageState extends ConsumerState<DriverTrackingMapPage>
    with WidgetsBindingObserver {
  GoogleMapController? _controller;
  int _googleMapGeneration = 0;
  bool _mapSurfaceLost = false;
  Set<Polyline> _polylines = {};
  List<LatLng> _decodedRoadPoints = [];
  LatLng? _initialCenter;
  bool _focusedOnLiveDriver = false;
  LatLng? _clientPosition;
  LatLng? _snappedDriverPosition;
  LatLng? _snappedClientRoutePosition;
  String? _lastFittedPair;
  bool _isFetchingDirections = false;
  bool _isSnappingRoadPoints = false;
  DateTime? _lastDirectionsAt;
  LatLng? _lastDirectionsFrom;
  DateTime? _lastRoadSnapAt;
  LatLng? _lastRoadSnapFrom;
  LatLng? _lastClientCameraAnchor;
  double? _lastClientCameraBearing;
  bool _initialCenterResolved = false;
  String? _routeDuration;
  int? _lastKnownTrackingTimestamp;
  bool _everReceivedLiveTracking = false;
  bool _markerIconsLoadInProgress = false;
  bool _markerIconsReady = false;
  bool _driverInfoWindowOpenScheduled = false;
  DateTime? _lastDriverInfoWindowOpenAt;

  /// Keeps last pin + "stopped sharing" banner when RTDB node is removed later.
  DriverTrackingPoint? _stoppedSnapshot;
  BitmapDescriptor _driverMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(
    BitmapDescriptor.hueAzure,
  );
  BitmapDescriptor _clientMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(
    BitmapDescriptor.hueRed,
  );
  BitmapDescriptor _storeMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(
    BitmapDescriptor.hueOrange,
  );

  static const int _directionsRefreshSeconds = 90;
  static const double _directionsRefreshMeters = 250;
  static const int _roadsSnapRefreshSeconds = 8;
  static const double _roadsSnapRefreshMeters = 12;
  static const double _maxSnapDriftMeters = 35;
  static const double _arrivedHideRouteMeters = 18;
  static const double _arrivedBannerMeters = 35;
  static const int _staleUpdateSeconds = 90;
  static const int _veryStaleUpdateSeconds = 240;
  static const double _clientCameraMinMoveM = 12;
  static const double _clientCameraMinTurnDeg = 10;
  static const Color _routeColor = Color(0xFF1565C0);
  static const double _walkingConnectorDashMetersMin = 3.5;
  static final List<PatternItem> _routeWalkingConnectorPattern = <PatternItem>[
    PatternItem.dash(24),
    PatternItem.gap(14),
  ];

  late final String _routeId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _routeId = ActiveRoute.orderTracking(widget.orderId);
    ActiveRoute.enter(_routeId);
    FeatureFlagsService.instance.addListener(_onFlagsChanged);
    if (!FeatureFlagsService.instance.isOn(FeatureFlagKeys.clientTrackDriver)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.maybePop(context);
      });
      return;
    }
    if (widget.destinationLat != null && widget.destinationLng != null) {
      _initialCenter = LatLng(widget.destinationLat!, widget.destinationLng!);
    } else {
      _initialCenter = _fallbackCenter;
    }
    _initialCenterResolved = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initMarkerIcons();
    });
    _resolveClientPosition();
    _bootstrapInitialCenter();
  }

  void _onFlagsChanged() {
    if (!FeatureFlagsService.instance.isOn(FeatureFlagKeys.clientTrackDriver) &&
        mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        if (route != null && !route.isCurrent) return;
        Navigator.maybePop(context);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ActiveRoute.leave(_routeId);
    FeatureFlagsService.instance.removeListener(_onFlagsChanged);
    super.dispose();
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
  void reassemble() {
    super.reassemble();
    _markerIconsReady = false;
    _markerIconsLoadInProgress = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _initMarkerIcons();
    });
  }

  Future<void> _initMarkerIcons() async {
    if (_markerIconsReady || _markerIconsLoadInProgress) return;
    _markerIconsLoadInProgress = true;
    try {
      final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio;
      final results = await Future.wait([
        _buildBadgeMapMarker(
          iconAssetPath: MapMarkerAssets.mopedPackage,
          iconBackground: const Color(0xFF1E88E5),
          logicalSize: 58,
          devicePixelRatio: dpr,
        ),
        MapMarkerAssets.load(
          MapMarkerAssets.personPin,
          logicalSize: 68,
          tint: MapMarkerAssets.clientRed,
          devicePixelRatio: dpr,
        ),
        MapMarkerAssets.load(
          MapMarkerAssets.distance,
          logicalSize: 64,
          tint: Colors.black,
          devicePixelRatio: dpr,
        ),
      ]);

      if (!mounted) return;
      setState(() {
        _driverMarkerIcon = results[0];
        _clientMarkerIcon = results[1];
        _storeMarkerIcon = results[2];
        _markerIconsReady = true;
      });
    } catch (_) {
      // Keep default marker icons if asset load fails.
    } finally {
      _markerIconsLoadInProgress = false;
    }
  }

  Future<BitmapDescriptor> _buildBadgeMapMarker({
    IconData? icon,
    String? iconAssetPath,
    required Color iconBackground,
    required double logicalSize,
    double? devicePixelRatio,
  }) async {
    final dpr =
        devicePixelRatio ??
        ui.PlatformDispatcher.instance.views.first.devicePixelRatio;
    final size = (logicalSize * dpr).round();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final circleRadius = size * 0.38;
    final circleCenter = Offset(size / 2, size / 2);
    canvas.drawCircle(
      circleCenter.translate(0, 2 * dpr),
      circleRadius + 3 * dpr,
      Paint()..color = const Color(0x22000000),
    );
    canvas.drawCircle(
      circleCenter,
      circleRadius + 3 * dpr,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      circleCenter,
      circleRadius,
      Paint()..color = iconBackground,
    );

    if (iconAssetPath != null) {
      final iconImage = await _decodeMarkerAsset(iconAssetPath);
      final iconSize = circleRadius * 1.38;
      final iconRect = Rect.fromCenter(
        center: circleCenter,
        width: iconSize,
        height: iconSize,
      );
      canvas.drawImageRect(
        iconImage,
        Rect.fromLTWH(
          0,
          0,
          iconImage.width.toDouble(),
          iconImage.height.toDouble(),
        ),
        iconRect,
        Paint()
          ..filterQuality = FilterQuality.high
          ..colorFilter = const ColorFilter.mode(Colors.white, BlendMode.srcIn),
      );
      iconImage.dispose();
    } else if (icon != null) {
      final iconPainter = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: 27 * dpr,
            color: Colors.white,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      iconPainter.paint(
        canvas,
        circleCenter - Offset(iconPainter.width / 2, iconPainter.height / 2),
      );
    }

    final image = await recorder.endRecording().toImage(size, size);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) throw Exception('marker bytes unavailable');
    return BitmapDescriptor.bytes(
      byteData.buffer.asUint8List(),
      imagePixelRatio: dpr,
      width: logicalSize,
      height: logicalSize,
    );
  }

  Future<ui.Image> _decodeMarkerAsset(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  void _showDriverInfoWindowSoon() {
    final now = DateTime.now();
    final lastOpen = _lastDriverInfoWindowOpenAt;
    if (_controller == null || _driverInfoWindowOpenScheduled) return;
    if (lastOpen != null &&
        now.difference(lastOpen) < const Duration(milliseconds: 900)) {
      return;
    }

    _driverInfoWindowOpenScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 180));
      _driverInfoWindowOpenScheduled = false;
      if (!mounted || _controller == null) return;
      try {
        await _controller!.showMarkerInfoWindow(const MarkerId('driver'));
        _lastDriverInfoWindowOpenAt = DateTime.now();
      } catch (_) {
        // Marker may not be mounted yet on the native map surface.
      }
    });
  }

  Future<void> _resolveClientPosition() async {
    if (widget.destinationLat != null && widget.destinationLng != null) {
      setState(() {
        _clientPosition = LatLng(
          widget.destinationLat!,
          widget.destinationLng!,
        );
        _initialCenter ??= _clientPosition;
      });
      return;
    }

    // Fallback for legacy/partial backend data: use device location so map still works.
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted) return;
      setState(() {
        _clientPosition = LatLng(pos.latitude, pos.longitude);
        if (_lastKnownTrackingTimestamp == null) {
          _initialCenter = _clientPosition;
        }
      });
    } catch (_) {
      // Keep map visible even if fallback cannot be resolved.
    }
  }

  Future<void> _bootstrapInitialCenter() async {
    try {
      final latest = await ref
          .read(trackingRepositoryProvider)
          .getLatestTracking(widget.orderId);

      if (!mounted) return;

      if (latest != null) {
        setState(() {
          _initialCenter = LatLng(latest.lat, latest.lng);
        });
        _lastKnownTrackingTimestamp = latest.timestamp;
        if (_controller != null) {
          _controller!.animateCamera(
            CameraUpdate.newLatLngZoom(_initialCenter!, 16),
          );
        }
        return;
      }

      if (_clientPosition != null) {
        setState(() {
          _initialCenter = _clientPosition;
        });
      }
    } catch (_) {
      if (!mounted) return;
      if (_clientPosition != null) {
        setState(() {
          _initialCenter = _clientPosition;
        });
      }
    }
  }

  LatLng get _fallbackCenter {
    if (_clientPosition != null) {
      return _clientPosition!;
    }
    // Casablanca fallback to avoid invalid camera position
    return const LatLng(33.5731, -7.5898);
  }

  @override
  Widget build(BuildContext context) {
    if (!_markerIconsReady && !_markerIconsLoadInProgress) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _initMarkerIcons();
      });
    }

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppBar(
        title: Text(
          '${_tr('driver_tracking_page.title', 'Track Driver')} • ${widget.orderLabel}',
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.black,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryYellow, accentYellow],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
      ),
      body: StreamBuilder<DriverTrackingPoint?>(
        stream: ref
            .read(trackingControllerProvider.notifier)
            .trackingStreamForOrder(widget.orderId),
        builder: (context, snapshot) {
          final tracking = snapshot.data;
          _syncTrackingSnapshot(tracking);

          final wrongDriver =
              tracking != null &&
              widget.expectedDriverId != null &&
              tracking.driverId != widget.expectedDriverId;
          final stoppedByDriver =
              !wrongDriver &&
              ((tracking != null && tracking.stoppedByDriver) ||
                  (tracking == null && _stoppedSnapshot != null));
          final driverOnAnotherDelivery =
              tracking != null &&
              !wrongDriver &&
              tracking.driverOnAnotherDelivery;
          final trackingEnded =
              tracking == null &&
              _stoppedSnapshot == null &&
              _everReceivedLiveTracking &&
              !wrongDriver;
          final isActivelySharing =
              tracking != null &&
              !wrongDriver &&
              !driverOnAnotherDelivery &&
              tracking.isActivelySharing;
          final hasDriverLocation = isActivelySharing;
          final displayPoint = wrongDriver || driverOnAnotherDelivery
              ? null
              : (tracking ?? _stoppedSnapshot);
          final rawDriverPos = displayPoint != null
              ? LatLng(displayPoint.lat, displayPoint.lng)
              : null;
          // Live updates only while sharing; after stop, keep last known pin.
          final driverPos = isActivelySharing ? rawDriverPos : null;
          final lastKnownDriverPos = stoppedByDriver ? rawDriverPos : driverPos;
          // Keep snapped points for route quality only.
          final routeDriverPos = _effectiveRouteDriverPosition(rawDriverPos);
          final clientPos = _clientPosition;
          final routeClientPos = _snappedClientRoutePosition ?? clientPos;
          final storePos = (widget.storeLat != null && widget.storeLng != null)
              ? LatLng(widget.storeLat!, widget.storeLng!)
              : null;
          final arrivalClientPos = clientPos ?? routeClientPos;
          final isArrivedForRoute =
              driverPos != null &&
              arrivalClientPos != null &&
              Geolocator.distanceBetween(
                    driverPos.latitude,
                    driverPos.longitude,
                    arrivalClientPos.latitude,
                    arrivalClientPos.longitude,
                  ) <=
                  _arrivedHideRouteMeters;

          if (driverPos != null &&
              _controller != null &&
              !_focusedOnLiveDriver) {
            _focusedOnLiveDriver = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _animateClientPerspectiveCamera(
                driverPos: driverPos,
                clientPos: _clientPosition,
                force: true,
              );
            });
          }

          if (lastKnownDriverPos == null && !_initialCenterResolved) {
            return const Center(child: CircularProgressIndicator());
          }

          if (rawDriverPos != null && isActivelySharing) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _snapDriverLocationIfNeeded(rawDriverPos);
            });
          }

          final markers = <Marker>{};

          final markerPos = driverPos ?? lastKnownDriverPos;
          if (markerPos != null && displayPoint != null) {
            _showDriverInfoWindowSoon();
            markers.add(
              Marker(
                markerId: const MarkerId('driver'),
                position: markerPos,
                infoWindow: InfoWindow(
                  title: stoppedByDriver
                      ? _tr(
                          'driver_tracking_page.driver_stopped_marker',
                          'Driver (live tracking stopped)',
                        )
                      : _tr('driver_tracking_page.your_order', 'Your order'),
                ),
                icon: _driverMarkerIcon,
                anchor: const Offset(0.5, 0.5),
              ),
            );
          }

          if (clientPos != null) {
            markers.add(
              Marker(
                markerId: const MarkerId('client'),
                position: clientPos,
                infoWindow: InfoWindow(
                  title: _tr('driver_tracking_page.client', 'Client'),
                ),
                icon: _clientMarkerIcon,
                anchor: const Offset(0.5, 0.92),
              ),
            );
          }

          if (storePos != null) {
            markers.add(
              Marker(
                markerId: const MarkerId('store'),
                position: storePos,
                infoWindow: InfoWindow(
                  title: widget.storeLabel?.trim().isNotEmpty == true
                      ? widget.storeLabel!.trim()
                      : _tr('driver_tracking_page.store', 'Store'),
                ),
                icon: _storeMarkerIcon,
                anchor: const Offset(0.5, 0.5),
              ),
            );
          }

          // Road-only route rendering: no straight lines.
          if (routeDriverPos != null && routeClientPos != null) {
            if (isArrivedForRoute) {
              if (_polylines.isNotEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _clearRoute();
                });
              }
            } else {
              final pairKey =
                  '${routeDriverPos.latitude.toStringAsFixed(5)},${routeDriverPos.longitude.toStringAsFixed(5)}|'
                  '${routeClientPos.latitude.toStringAsFixed(5)},${routeClientPos.longitude.toStringAsFixed(5)}';

              if (_controller != null && _lastFittedPair != pairKey) {
                _lastFittedPair = pairKey;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _rebuildRoutePolylinesIfReady(
                    driver: rawDriverPos ?? routeDriverPos,
                    client: clientPos ?? routeClientPos,
                  );
                  _animateClientPerspectiveCamera(
                    driverPos: rawDriverPos ?? routeDriverPos,
                    clientPos: clientPos ?? routeClientPos,
                    force: true,
                  );
                });
              }

              if (_shouldRefreshDirections(rawDriverPos ?? routeDriverPos)) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _fetchDirectionsIfNeeded(
                    rawDriverPos ?? routeDriverPos,
                    clientPos ?? routeClientPos,
                  );
                });
              }
            }
          }

          final banner = _resolveTrackingBanner(
            snapshotHasError: snapshot.hasError,
            wrongDriver: wrongDriver,
            driverOnAnotherDelivery: driverOnAnotherDelivery,
            stoppedByDriver: stoppedByDriver,
            trackingEnded: trackingEnded,
            hasDriverLocation: hasDriverLocation,
            hasArrived:
                markerPos != null &&
                arrivalClientPos != null &&
                Geolocator.distanceBetween(
                      markerPos.latitude,
                      markerPos.longitude,
                      arrivalClientPos.latitude,
                      arrivalClientPos.longitude,
                    ) <=
                    _arrivedBannerMeters,
            liveTimestampMs: tracking?.timestamp,
          );
          final bannerMessage = banner.message;
          final bannerColor = banner.color;
          final isLiveTracking = banner.isLive;

          return Stack(
            children: [
              GoogleMap(
                key: ValueKey('tracking_map_$_googleMapGeneration'),
                initialCameraPosition: CameraPosition(
                  target: markerPos ?? _initialCenter ?? _fallbackCenter,
                  zoom: 15,
                ),
                markers: markers,
                polylines: stoppedByDriver ? {} : _polylines,
                myLocationEnabled: false,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                onMapCreated: (controller) {
                  _controller = controller;
                  final clientTarget = clientPos ?? _clientPosition;
                  if (markerPos != null && clientTarget != null) {
                    _animateClientPerspectiveCamera(
                      driverPos: markerPos,
                      clientPos: clientTarget,
                      force: true,
                    );
                    _showDriverInfoWindowSoon();
                  } else {
                    final target =
                        markerPos ?? _initialCenter ?? _fallbackCenter;
                    controller.animateCamera(
                      CameraUpdate.newLatLngZoom(target, 15),
                    );
                  }
                },
              ),
              if (bannerMessage != null)
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: bannerColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      bannerMessage,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              _buildTrackingSummarySection(
                markerPos,
                isLiveTracking: isLiveTracking,
                shouldHideEta: snapshot.hasError || !isLiveTracking,
              ),
            ],
          );
        },
      ),
    );
  }

  void _syncTrackingSnapshot(DriverTrackingPoint? tracking) {
    if (tracking != null &&
        widget.expectedDriverId != null &&
        tracking.driverId != widget.expectedDriverId) {
      return;
    }

    if (tracking != null) {
      _lastKnownTrackingTimestamp = tracking.timestamp;
      if (tracking.isActivelySharing) {
        _everReceivedLiveTracking = true;
        _stoppedSnapshot = null;
      } else if (tracking.stoppedByDriver) {
        _stoppedSnapshot = tracking;
      }
    }
  }

  _TrackingBanner _resolveTrackingBanner({
    required bool snapshotHasError,
    required bool wrongDriver,
    required bool driverOnAnotherDelivery,
    required bool stoppedByDriver,
    required bool trackingEnded,
    required bool hasDriverLocation,
    required bool hasArrived,
    required int? liveTimestampMs,
  }) {
    const liveColor = Color(0xFF1E88E5);
    const warnColor = AppColors.primary;
    const errorColor = Color(0xFFD32F2F);
    const okColor = Color(0xFF25A565);

    if (snapshotHasError) {
      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.tracking_unavailable',
          'Driver live location is unavailable right now. Please try again shortly.',
        ),
        color: warnColor,
      );
    }

    if (hasArrived) {
      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.driver_arrived',
          'Driver has arrived at your location.',
        ),
        color: okColor,
      );
    }

    if (wrongDriver) {
      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.driver_on_another_delivery',
          'Your driver is currently handling another delivery. Please check back in a moment.',
        ),
        color: warnColor,
      );
    }

    if (driverOnAnotherDelivery) {
      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.driver_on_another_delivery',
          'Your driver is currently handling another delivery. Please check back in a moment.',
        ),
        color: warnColor,
      );
    }

    if (stoppedByDriver) {
      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.driver_stopped_sharing',
          'Your driver stopped live location sharing. The map will update when they start sharing again.',
        ),
        color: warnColor,
      );
    }

    if (trackingEnded) {
      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.tracking_ended',
          'Driver live tracking has ended for this order.',
        ),
        color: okColor,
      );
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final lastUpdateMs = liveTimestampMs ?? _lastKnownTrackingTimestamp;
    final ageSeconds = lastUpdateMs != null
        ? ((nowMs - lastUpdateMs) / 1000).floor()
        : null;

    if (!hasDriverLocation) {
      if (!_everReceivedLiveTracking && lastUpdateMs == null) {
        return _TrackingBanner(
          message: _tr(
            'driver_tracking_page.waiting_updates',
            'Waiting for your driver to start sharing live location...',
          ),
          color: liveColor,
        );
      }

      if (ageSeconds != null && ageSeconds >= _veryStaleUpdateSeconds) {
        return _TrackingBanner(
          message: _tr(
            'driver_tracking_page.driver_location_paused',
            'Your driver GPS may be off or the driver may have weak signal. The map will update when the driver location is available.',
          ),
          color: errorColor,
        );
      }

      if (ageSeconds != null && ageSeconds >= _staleUpdateSeconds) {
        return _TrackingBanner(
          message: _tr(
            'driver_tracking_page.last_update_ago',
            'Last driver location update: {ago} ago. The driver may be in a weak signal area.',
          ).replaceAll('{ago}', _formatElapsedAge(ageSeconds)),
          color: warnColor,
        );
      }

      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.location_not_sharing',
          'Your driver has not started sharing live location for this order yet.',
        ),
        color: warnColor,
      );
    }

    if (ageSeconds != null && ageSeconds >= _veryStaleUpdateSeconds) {
      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.driver_location_paused',
          'Your driver GPS may be off or the driver may have weak signal. The map will update when the driver location is available.',
        ),
        color: errorColor,
      );
    }

    if (ageSeconds != null && ageSeconds >= _staleUpdateSeconds) {
      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.last_update_ago',
          'Last driver location update: {ago} ago. The driver may be in a weak signal area.',
        ).replaceAll('{ago}', _formatElapsedAge(ageSeconds)),
        color: warnColor,
      );
    }

    return const _TrackingBanner(isLive: true);
  }

  Widget _buildTrackingSummarySection(
    LatLng? driverPos, {
    required bool isLiveTracking,
    required bool shouldHideEta,
  }) {
    final title = widget.driverName?.trim().isNotEmpty == true
        ? widget.driverName!.trim()
        : _tr('driver_tracking_page.your_driver', 'Your driver');
    // Do not show phone number — in-app order chat only (no SMS / call).
    final subtitle = isLiveTracking
        ? _tr(
            'driver_tracking_page.live_tracking_active',
            'Live tracking active',
          )
        : _tr(
            'driver_tracking_page.waiting_updates',
            'Waiting for your driver to start sharing live location...',
          );
    final etaText = shouldHideEta
        ? _tr(
            'driver_tracking_page.eta_temporarily_unavailable',
            'ETA temporarily unavailable',
          )
        : _computeEtaText(driverPos, _clientPosition);
    final addressText = widget.destinationAddress?.trim().isNotEmpty == true
        ? widget.destinationAddress!.trim()
        : (widget.destinationLabel?.trim().isNotEmpty == true
              ? widget.destinationLabel!.trim()
              : _tr(
                  'driver_tracking_page.destination_not_provided',
                  'Destination not provided',
                ));

    final mq = MediaQuery.of(context);
    final safeBottom = mq.viewPadding.bottom > mq.padding.bottom
        ? mq.viewPadding.bottom
        : mq.padding.bottom;
    return Positioned(
      left: 12,
      right: 12,
      bottom: 12 + safeBottom,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22000000),
              blurRadius: 12,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF7EE),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: const Color(0xFF25A565),
                    child: Text(
                      title.isNotEmpty ? title[0].toUpperCase() : 'D',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF5F6368),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Builder(
                    builder: (context) {
                      return _buildActionIcon(
                        icon: Icons.chat_bubble_outline_rounded,
                        onTap: _openOrderChat,
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _buildInfoRow(
              icon: Icons.schedule_rounded,
              title: _tr('driver_tracking_page.delivery_time', 'Delivery Time'),
              value: etaText,
            ),
            const SizedBox(height: 10),
            _buildInfoRow(
              icon: Icons.location_on_outlined,
              title: _tr(
                'driver_tracking_page.delivery_address',
                'Delivery Address',
              ),
              value: addressText,
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _centerOnDriver(driverPos),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF1E88E5),
                ),
                icon: const Icon(Icons.my_location_rounded, size: 18),
                label: Text(
                  _tr(
                    'driver_tracking_page.center_on_driver',
                    'Center on driver',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionIcon({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: const Color(0xFF25A565),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: const Color(0x1125A565),
            borderRadius: BorderRadius.circular(17),
          ),
          child: Icon(icon, color: const Color(0xFF25A565), size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: Color(0xFF5F6368)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _openOrderChat() {
    final custom = widget.onOpenChat;
    if (custom != null) {
      custom();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderChatPage(
          orderId: widget.orderId,
          isDriver: false,
          peerName: widget.driverName,
          peerAvatar: widget.driverAvatar,
          orderLabel: widget.orderLabel,
          allowSend: true,
        ),
      ),
    );
  }

  void _centerOnDriver(LatLng? driverPos) {
    if (_controller == null) return;
    if (driverPos != null) {
      _animateClientPerspectiveCamera(
        driverPos: driverPos,
        clientPos: _clientPosition,
        force: true,
      );
      return;
    }
    final target = _initialCenter ?? _fallbackCenter;
    _controller!.animateCamera(CameraUpdate.newLatLngZoom(target, 16));
  }

  void _animateClientPerspectiveCamera({
    required LatLng driverPos,
    required LatLng? clientPos,
    bool force = false,
  }) {
    if (_controller == null || clientPos == null) {
      _controller?.animateCamera(CameraUpdate.newLatLngZoom(driverPos, 16));
      return;
    }

    final bearing = _bearingBetween(clientPos, driverPos);
    final shouldMove =
        force ||
        _lastClientCameraAnchor == null ||
        _metersBetween(_lastClientCameraAnchor!, driverPos) >=
            _clientCameraMinMoveM ||
        _lastClientCameraBearing == null ||
        _bearingDeltaDegrees(_lastClientCameraBearing!, bearing) >=
            _clientCameraMinTurnDeg;

    if (!shouldMove) return;

    _lastClientCameraAnchor = driverPos;
    _lastClientCameraBearing = bearing;
    final camera = _clientPerspectiveCameraPosition(
      clientPos: clientPos,
      driverPos: driverPos,
      bearing: bearing,
    );
    _controller!.animateCamera(CameraUpdate.newCameraPosition(camera));
  }

  CameraPosition _clientPerspectiveCameraPosition({
    required LatLng clientPos,
    required LatLng driverPos,
    required double bearing,
  }) {
    final distance = _metersBetween(clientPos, driverPos);
    final lookAheadMeters = _clientCameraLookAheadMeters(distance);
    return CameraPosition(
      target: _projectForward(clientPos, bearing, lookAheadMeters),
      zoom: _clientCameraZoom(distance),
      tilt: _clientCameraTilt(distance),
      bearing: bearing,
    );
  }

  double _clientCameraLookAheadMeters(double distanceMeters) {
    if (distanceMeters <= 120) return 35;
    // Keep the camera "behind" the client, but center farther ahead as the
    // driver gets farther away so both client and driver remain visible.
    return (distanceMeters * 0.48).clamp(60.0, 2500.0).toDouble();
  }

  double _clientCameraZoom(double distanceMeters) {
    if (distanceMeters <= 120) return 18.2;
    if (distanceMeters <= 250) return 17.2;
    if (distanceMeters <= 500) return 16.4;
    if (distanceMeters <= 900) return 15.7;
    if (distanceMeters <= 1500) return 15.0;
    if (distanceMeters <= 2500) return 14.3;
    if (distanceMeters <= 4000) return 13.6;
    if (distanceMeters <= 7000) return 12.9;
    return 12.2;
  }

  double _clientCameraTilt(double distanceMeters) {
    if (distanceMeters <= 900) return 55;
    if (distanceMeters <= 2500) return 45;
    return 35;
  }

  LatLng _projectForward(LatLng start, double bearingDeg, double meters) {
    const earthRadius = 6378137.0;
    final bearing = bearingDeg * math.pi / 180;
    final lat1 = start.latitude * math.pi / 180;
    final lng1 = start.longitude * math.pi / 180;
    final ratio = meters / earthRadius;

    final lat2 = math.asin(
      math.sin(lat1) * math.cos(ratio) +
          math.cos(lat1) * math.sin(ratio) * math.cos(bearing),
    );
    final lng2 =
        lng1 +
        math.atan2(
          math.sin(bearing) * math.sin(ratio) * math.cos(lat1),
          math.cos(ratio) - math.sin(lat1) * math.sin(lat2),
        );

    return LatLng(lat2 * 180 / math.pi, lng2 * 180 / math.pi);
  }

  double _bearingBetween(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180;
    final lat2 = to.latitude * math.pi / 180;
    final dLng = (to.longitude - from.longitude) * math.pi / 180;

    final y = math.sin(dLng) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);

    return _normalizeBearing(math.atan2(y, x) * 180 / math.pi);
  }

  double _normalizeBearing(double bearing) {
    var normalized = bearing % 360;
    if (normalized < 0) normalized += 360;
    return normalized;
  }

  double _bearingDeltaDegrees(double bearingA, double bearingB) {
    final diff = (_normalizeBearing(bearingA) - _normalizeBearing(bearingB))
        .abs();
    return diff > 180 ? 360 - diff : diff;
  }

  void _rebuildRoutePolylinesIfReady({
    required LatLng driver,
    required LatLng client,
  }) {
    if (_decodedRoadPoints.length < 2 || !mounted) return;
    setState(() {
      _rebuildRoutePolylines(driver: driver, client: client);
    });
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

  void _rebuildRoutePolylines({
    required LatLng driver,
    required LatLng client,
  }) {
    final route = _decodedRoadPoints;
    final polylines = <Polyline>{};

    if (route.length < 2) {
      _polylines = {};
      return;
    }

    final snapD = _closestSnapOnRoute(driver, route);
    final snapC = _closestSnapOnRoute(client, route);
    final cum = _routeCumulativeMeters(route);
    final ordD = _snapPathMeters(route, cum, snapD);
    final ordC = _snapPathMeters(route, cum, snapC);

    final roadPoints = ordD <= ordC
        ? _sliceRoadAlongRoute(route, snapD, snapC)
        : route;

    polylines.add(
      Polyline(
        polylineId: const PolylineId('driver_to_client_road'),
        points: roadPoints,
        width: 6,
        color: _routeColor,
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
          color: _routeColor.withValues(alpha: 0.85),
          width: 7,
          geodesic: false,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          zIndex: 3,
        ),
      );
    }

    if (_metersBetween(snapC.point, client) >= _walkingConnectorDashMetersMin) {
      polylines.add(
        Polyline(
          polylineId: const PolylineId('route_connector_client'),
          points: [snapC.point, client],
          patterns: _routeWalkingConnectorPattern,
          color: _routeColor.withValues(alpha: 0.85),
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

  bool _shouldRefreshDirections(LatLng driverPos) {
    if (_isFetchingDirections) return false;
    if (_lastDirectionsAt == null || _lastDirectionsFrom == null) return true;

    final secondsSinceLast = DateTime.now()
        .difference(_lastDirectionsAt!)
        .inSeconds;
    if (secondsSinceLast >= _directionsRefreshSeconds) return true;

    final movedMeters = Geolocator.distanceBetween(
      _lastDirectionsFrom!.latitude,
      _lastDirectionsFrom!.longitude,
      driverPos.latitude,
      driverPos.longitude,
    );

    return movedMeters >= _directionsRefreshMeters;
  }

  void _clearRoute() {
    if (!mounted) return;
    setState(() {
      _decodedRoadPoints = [];
      _polylines = {};
    });
  }

  Future<void> _snapDriverLocationIfNeeded(LatLng rawDriverPos) async {
    if (_isSnappingRoadPoints) return;

    if (_lastRoadSnapAt != null && _lastRoadSnapFrom != null) {
      final seconds = DateTime.now().difference(_lastRoadSnapAt!).inSeconds;
      final moved = Geolocator.distanceBetween(
        _lastRoadSnapFrom!.latitude,
        _lastRoadSnapFrom!.longitude,
        rawDriverPos.latitude,
        rawDriverPos.longitude,
      );
      if (seconds < _roadsSnapRefreshSeconds &&
          moved < _roadsSnapRefreshMeters) {
        return;
      }
    }

    _isSnappingRoadPoints = true;
    try {
      final snapped = await _snapPointToRoad(rawDriverPos);
      _lastRoadSnapAt = DateTime.now();
      _lastRoadSnapFrom = rawDriverPos;
      if (snapped == null || !mounted) return;

      if (_snappedDriverPosition == null ||
          _metersBetween(_snappedDriverPosition!, snapped) > 2) {
        setState(() {
          _snappedDriverPosition = snapped;
        });
      }
    } catch (_) {
      // If snapping fails temporarily, keep latest known position.
    } finally {
      _isSnappingRoadPoints = false;
    }
  }

  Future<LatLng?> _snapPointToRoad(LatLng point) async {
    try {
      final url = Uri.parse(
        'https://roads.googleapis.com/v1/snapToRoads'
        '?path=${point.latitude},${point.longitude}'
        '&interpolate=false'
        '&key=${GoogleMapsConfig.apiKey}',
      );

      final response = await http.get(
        url,
        headers: GoogleMapsConfig.httpHeaders,
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final snappedPoints = data['snappedPoints'] as List?;
      if (snappedPoints == null || snappedPoints.isEmpty) return null;

      final location = snappedPoints.first['location'] as Map<String, dynamic>?;
      if (location == null) return null;

      final lat = (location['latitude'] as num?)?.toDouble();
      final lng = (location['longitude'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;

      return LatLng(lat, lng);
    } catch (_) {
      return null;
    }
  }

  Future<void> _fetchDirectionsIfNeeded(LatLng from, LatLng to) async {
    if (_isFetchingDirections) return;
    _isFetchingDirections = true;
    try {
      final snappedFrom = await _snapPointToRoad(from) ?? from;
      final snappedTo = await _snapPointToRoad(to) ?? to;

      if (mounted) {
        setState(() {
          _snappedDriverPosition = snappedFrom;
          _snappedClientRoutePosition = snappedTo;
        });
      } else {
        _snappedDriverPosition = snappedFrom;
        _snappedClientRoutePosition = snappedTo;
      }

      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/directions/json'
        '?origin=${snappedFrom.latitude},${snappedFrom.longitude}'
        '&destination=${snappedTo.latitude},${snappedTo.longitude}'
        '&mode=driving'
        '&key=${GoogleMapsConfig.apiKey}',
      );

      final response = await http.get(
        url,
        headers: GoogleMapsConfig.httpHeaders,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final routes = data['routes'] as List?;
      if (routes == null || routes.isEmpty) return;

      final legs = routes[0]['legs'] as List?;
      if (legs != null && legs.isNotEmpty) {
        final durationText = legs[0]['duration']?['text']?.toString();
        if (durationText != null && durationText.trim().isNotEmpty) {
          if (mounted) {
            setState(() {
              _routeDuration = durationText;
            });
          } else {
            _routeDuration = durationText;
          }
        }
      }

      final points =
          routes[0]['overview_polyline']?['points']?.toString() ?? '';
      if (points.isEmpty) return;

      final decoded = _decodePolyline(points);
      if (decoded.length < 2) return;
      if (!mounted) return;
      setState(() {
        _decodedRoadPoints = decoded;
        _rebuildRoutePolylines(driver: from, client: to);
      });
      _lastDirectionsAt = DateTime.now();
      _lastDirectionsFrom = from;
    } catch (_) {
      // Keep previous road polyline if API fails temporarily.
    } finally {
      _isFetchingDirections = false;
    }
  }

  LatLng? _effectiveRouteDriverPosition(LatLng? rawDriverPos) {
    final snapped = _snappedDriverPosition;
    if (rawDriverPos == null) return snapped;
    if (snapped == null) return rawDriverPos;

    final driftMeters = _metersBetween(rawDriverPos, snapped);
    if (driftMeters > _maxSnapDriftMeters) {
      return rawDriverPos;
    }

    return snapped;
  }

  List<LatLng> _decodePolyline(String encoded) {
    final points = <LatLng>[];
    int index = 0;
    int lat = 0;
    int lng = 0;

    while (index < encoded.length) {
      int b;
      int shift = 0;
      int result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final dLat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lat += dLat;

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final dLng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lng += dLng;

      points.add(LatLng(lat / 1E5, lng / 1E5));
    }
    return points;
  }

  double _metersBetween(LatLng a, LatLng b) {
    return Geolocator.distanceBetween(
      a.latitude,
      a.longitude,
      b.latitude,
      b.longitude,
    );
  }

  String _computeEtaText(LatLng? driverPos, LatLng? clientPos) {
    if (_routeDuration != null && _routeDuration!.trim().isNotEmpty) {
      return _routeDuration!;
    }

    if (driverPos != null && clientPos != null) {
      final meters = Geolocator.distanceBetween(
        driverPos.latitude,
        driverPos.longitude,
        clientPos.latitude,
        clientPos.longitude,
      );

      if (meters <= 20) {
        return _tr('driver_tracking_page.arrived_now', 'Arrived');
      }

      // Fallback ETA with city-driving average speed (~28 km/h).
      final minutes = ((meters / 1000) / 28 * 60).clamp(1, 120).round();
      return _tr(
        'driver_tracking_page.eta_estimate',
        '{min} min (est.)',
      ).replaceAll('{min}', minutes.toString());
    }

    return _tr('driver_tracking_page.calculating_eta', 'Calculating ETA...');
  }

  String _formatElapsedAge(int ageSeconds) {
    if (ageSeconds < 60) {
      return '$ageSeconds s';
    }
    final minutes = (ageSeconds / 60).floor();
    if (minutes < 60) {
      return '$minutes min';
    }
    final hours = (minutes / 60).floor();
    final remMin = minutes % 60;
    if (remMin == 0) {
      return '$hours h';
    }
    return '$hours h $remMin min';
  }
}

class _TrackingBanner {
  final String? message;
  final Color color;
  final bool isLive;

  const _TrackingBanner({
    this.message,
    this.color = const Color(0xFF1E88E5),
    this.isLive = false,
  });
}
