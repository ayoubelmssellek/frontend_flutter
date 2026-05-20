import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:food_app/models/app_feature_flags_model.dart';
import 'package:food_app/providers/feature_flags_provider.dart';
import 'package:food_app/repositories/tracking_repository.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/google_maps_config.dart';
import '../../providers/tracking_provider.dart';
import '../../utils/map_marker_assets.dart';

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (_) {
    return fallback;
  }
}

class DriverTrackingMapPage extends ConsumerStatefulWidget {
  final int orderId;
  final String orderLabel;
  final String? driverName;
  final String? driverPhone;
  final String? destinationLabel;
  final String? destinationAddress;
  final double? storeLat;
  final double? storeLng;
  final String? storeLabel;
  final double? destinationLat;
  final double? destinationLng;
  /// Assigned driver for this order — used to ignore stale/wrong Firebase nodes.
  final int? expectedDriverId;

  const DriverTrackingMapPage({
    super.key,
    required this.orderId,
    required this.orderLabel,
    this.expectedDriverId,
    this.driverName,
    this.driverPhone,
    this.destinationLabel,
    this.destinationAddress,
    this.storeLat,
    this.storeLng,
    this.storeLabel,
    this.destinationLat,
    this.destinationLng,
  });

  @override
  ConsumerState<DriverTrackingMapPage> createState() =>
      _DriverTrackingMapPageState();
}

class _DriverTrackingMapPageState extends ConsumerState<DriverTrackingMapPage> {
  GoogleMapController? _controller;
  Set<Polyline> _polylines = {};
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
  bool _initialCenterResolved = false;
  String? _routeDuration;
  int? _lastKnownTrackingTimestamp;
  bool _everReceivedLiveTracking = false;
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

  @override
  void initState() {
    super.initState();
    if (widget.destinationLat != null && widget.destinationLng != null) {
      _initialCenter = LatLng(widget.destinationLat!, widget.destinationLng!);
    } else {
      _initialCenter = _fallbackCenter;
    }
    _initialCenterResolved = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.invalidate(featureFlagsProvider);
    });
    _initMarkerIcons();
    _resolveClientPosition();
    _bootstrapInitialCenter();
  }

  Future<void> _initMarkerIcons() async {
    try {
      final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio;
      final results = await Future.wait([
        MapMarkerAssets.loadDriverNavigationBadge(
          logicalSize: 46,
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
      });
    } catch (_) {
      // Keep default marker icons if asset load fails.
    }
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
        desiredAccuracy: LocationAccuracy.high,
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
    return Scaffold(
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
              colors: [Color(0xFFCFC000), Color(0xFFFFD600)],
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

          final wrongDriver = tracking != null &&
              widget.expectedDriverId != null &&
              tracking.driverId != widget.expectedDriverId;
          final stoppedByDriver = !wrongDriver &&
              ((tracking != null && tracking.stoppedByDriver) ||
                  (tracking == null && _stoppedSnapshot != null));
          final trackingEnded = tracking == null &&
              _stoppedSnapshot == null &&
              _everReceivedLiveTracking &&
              !wrongDriver;
          final isActivelySharing =
              tracking != null && !wrongDriver && tracking.isActivelySharing;
          final hasDriverLocation = isActivelySharing;
          final displayPoint = wrongDriver
              ? null
              : (tracking ?? _stoppedSnapshot);
          final rawDriverPos = displayPoint != null
              ? LatLng(displayPoint.lat, displayPoint.lng)
              : null;
          // Live updates only while sharing; after stop, keep last known pin.
          final driverPos = isActivelySharing ? rawDriverPos : null;
          final lastKnownDriverPos =
              stoppedByDriver ? rawDriverPos : driverPos;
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
              _controller?.animateCamera(
                CameraUpdate.newLatLngZoom(driverPos, 16),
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
                      : '${_tr('driver_tracking_page.driver', 'Driver')} #${displayPoint.driverId}',
                ),
                icon: _driverMarkerIcon,
                anchor: const Offset(0.5, 0.5),
                flat: true,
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
                  _fitBothMarkers(routeDriverPos, routeClientPos);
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
                  final target =
                      markerPos ?? _initialCenter ?? _fallbackCenter;
                  controller.animateCamera(
                    CameraUpdate.newLatLngZoom(target, 15),
                  );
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
                shouldHideEta:
                    snapshot.hasError ||
                    !isLiveTracking,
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
    required bool stoppedByDriver,
    required bool trackingEnded,
    required bool hasDriverLocation,
    required bool hasArrived,
    required int? liveTimestampMs,
  }) {
    const liveColor = Color(0xFF1E88E5);
    const warnColor = Color(0xFFFF8F00);
    const errorColor = Color(0xFFD32F2F);
    const okColor = Color(0xFF25A565);

    if (snapshotHasError) {
      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.tracking_unavailable',
          'Unable to load live tracking at the moment. Please try again shortly.',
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
          'Live tracking has ended for this order.',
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
            'Waiting for driver location updates...',
          ),
          color: liveColor,
        );
      }

      if (ageSeconds != null && ageSeconds >= _veryStaleUpdateSeconds) {
        return _TrackingBanner(
          message: _tr(
            'driver_tracking_page.driver_location_paused',
            'Live location is currently paused (driver may have GPS off or weak signal). Try again shortly.',
          ),
          color: errorColor,
        );
      }

      if (ageSeconds != null && ageSeconds >= _staleUpdateSeconds) {
        return _TrackingBanner(
          message: _tr(
            'driver_tracking_page.last_update_ago',
            'Last update: {ago} ago. Driver may be in low signal area.',
          ).replaceAll('{ago}', _formatElapsedAge(ageSeconds)),
          color: warnColor,
        );
      }

      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.location_not_sharing',
          'Your driver is not sharing live location for this order right now.',
        ),
        color: warnColor,
      );
    }

    if (ageSeconds != null && ageSeconds >= _veryStaleUpdateSeconds) {
      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.driver_location_paused',
          'Live location is currently paused (driver may have GPS off or weak signal). Try again shortly.',
        ),
        color: errorColor,
      );
    }

    if (ageSeconds != null && ageSeconds >= _staleUpdateSeconds) {
      return _TrackingBanner(
        message: _tr(
          'driver_tracking_page.last_update_ago',
          'Last update: {ago} ago. Driver may be in low signal area.',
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
    final subtitle = widget.driverPhone?.trim().isNotEmpty == true
        ? widget.driverPhone!.trim()
        : isLiveTracking
            ? _tr(
                'driver_tracking_page.live_tracking_active',
                'Live tracking active',
              )
            : _tr(
                'driver_tracking_page.waiting_updates',
                'Waiting for driver location updates...',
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

    return Positioned(
      left: 12,
      right: 12,
      bottom: 14,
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
                      final flags =
                          ref.watch(featureFlagsProvider).valueOrNull ??
                          AppFeatureFlags.defaults();
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (flags.showSmsDriver) ...[
                            _buildActionIcon(
                              icon: Icons.chat_bubble_outline_rounded,
                              onTap: _openDriverChat,
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (flags.showCallDriver)
                            _buildActionIcon(
                              icon: Icons.call_outlined,
                              onTap: _callDriver,
                            ),
                        ],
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

  Future<void> _callDriver() async {
    final phone = widget.driverPhone?.trim();
    if (phone == null || phone.isEmpty) {
      _showHint(
        _tr(
          'driver_tracking_page.driver_phone_not_available',
          'Driver phone is not available.',
        ),
      );
      return;
    }

    final uri = Uri.parse('tel:$phone');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _showHint(
        _tr(
          'driver_tracking_page.could_not_open_phone',
          'Could not open phone dialer.',
        ),
      );
    }
  }

  Future<void> _openDriverChat() async {
    final phone = widget.driverPhone?.trim();
    if (phone == null || phone.isEmpty) {
      _showHint(
        _tr(
          'driver_tracking_page.driver_chat_not_available',
          'Driver chat is not available.',
        ),
      );
      return;
    }

    final uri = Uri.parse('sms:$phone');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _showHint(
        _tr(
          'driver_tracking_page.could_not_open_messages',
          'Could not open messages.',
        ),
      );
    }
  }

  void _centerOnDriver(LatLng? driverPos) {
    if (_controller == null) return;
    final target = driverPos ?? _initialCenter ?? _fallbackCenter;
    _controller!.animateCamera(CameraUpdate.newLatLngZoom(target, 16));
  }

  void _showHint(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  void _fitBothMarkers(LatLng a, LatLng b) {
    if (_controller == null) return;

    final south = a.latitude < b.latitude ? a.latitude : b.latitude;
    final north = a.latitude > b.latitude ? a.latitude : b.latitude;
    final west = a.longitude < b.longitude ? a.longitude : b.longitude;
    final east = a.longitude > b.longitude ? a.longitude : b.longitude;

    // Avoid invalid bounds when points are effectively the same.
    if ((north - south).abs() < 0.00001 && (east - west).abs() < 0.00001) {
      _controller!.animateCamera(CameraUpdate.newLatLngZoom(a, 16));
      return;
    }

    final bounds = LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    );

    _controller!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 70));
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

      final response = await http.get(url).timeout(const Duration(seconds: 8));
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

      final response = await http.get(url).timeout(const Duration(seconds: 10));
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

      final decoded = _stitchRouteEndpoints(
        snappedFrom,
        snappedTo,
        _decodePolyline(points),
      );
      if (!mounted) return;
      setState(() {
        _polylines = {
          Polyline(
            polylineId: const PolylineId('driver_to_client_road'),
            points: decoded,
            width: 5,
            color: const Color(0xFF1E88E5),
          ),
        };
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

  List<LatLng> _stitchRouteEndpoints(
    LatLng from,
    LatLng to,
    List<LatLng> route,
  ) {
    if (route.isEmpty) return [from, to];
    final points = List<LatLng>.from(route);

    if (_metersBetween(points.first, from) <= 20) {
      points[0] = from;
    } else {
      points.insert(0, from);
    }

    if (_metersBetween(points.last, to) <= 20) {
      points[points.length - 1] = to;
    } else {
      points.add(to);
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
