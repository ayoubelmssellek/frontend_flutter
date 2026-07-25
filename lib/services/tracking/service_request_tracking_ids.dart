/// Maps a service-request id onto the shared Firebase `tracking/{id}` namespace
/// without colliding with grocery order ids.
class ServiceRequestTrackingIds {
  ServiceRequestTrackingIds._();

  /// Grocery order autoincrement stays far below this in practice.
  static const int base = 1500000000;

  static int trackingKeyFor(int serviceRequestId) => base + serviceRequestId;

  static bool isServiceRequestKey(int key) => key >= base;

  static int? serviceRequestIdFrom(int key) =>
      isServiceRequestKey(key) ? key - base : null;
}
