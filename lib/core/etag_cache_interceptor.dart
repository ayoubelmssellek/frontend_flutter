import 'package:dio/dio.dart';

/// ETag / 304 client cache for public catalog GETs.
///
/// Flow:
///  1. First GET stores the response body + its ETag (in memory).
///  2. Next identical GET sends `If-None-Match`.
///  3. Server answers 304 (empty, tiny) → we return the cached body as a
///     normal 200 so callers never know the difference.
///
/// Memory-only by design: survives for the app session, resets on restart
/// (first paint after restart is handled by HomeSnapCache snapshots).
class EtagCacheInterceptor extends Interceptor {
  /// Only cache stable public catalog endpoints. Never auth/OTP/orders.
  static const _cacheablePaths = [
    '/feature-flags',
    '/business-types',
    '/promotional-banners',
    '/market-quick-access',
    '/businesses',
    '/weighable-store',
    '/catalog-hub',
    '/subcategories',
    '/drivers',
  ];

  static final Map<String, String> _etags = {};
  static final Map<String, Response<dynamic>> _responses = {};

  static bool _isCacheable(RequestOptions options) {
    if (options.method.toUpperCase() != 'GET') return false;
    return _cacheablePaths.any(options.path.contains);
  }

  static String _key(RequestOptions options) {
    final query = Uri(queryParameters: options.queryParameters.map(
      (k, v) => MapEntry(k, v.toString()),
    )).query;
    return '${options.path}?$query';
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (_isCacheable(options)) {
      final etag = _etags[_key(options)];
      if (etag != null) {
        options.headers['If-None-Match'] = etag;
      }
      // Let 304 reach onResponse instead of throwing.
      final prev = options.validateStatus;
      options.validateStatus =
          (status) => status == 304 || prev(status);
    }
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final options = response.requestOptions;
    if (!_isCacheable(options)) {
      handler.next(response);
      return;
    }

    final key = _key(options);

    if (response.statusCode == 304) {
      final cached = _responses[key];
      if (cached != null) {
        handler.next(
          Response(
            requestOptions: options,
            statusCode: 200,
            data: cached.data,
            headers: cached.headers,
          ),
        );
        return;
      }
      // 304 with nothing cached (shouldn't happen) — drop our etag and pass on.
      _etags.remove(key);
      handler.next(response);
      return;
    }

    if (response.statusCode == 200) {
      final etag = response.headers.value('etag');
      if (etag != null && etag.isNotEmpty) {
        _etags[key] = etag;
        _responses[key] = response;
      }
    }
    handler.next(response);
  }

  /// Clear everything (e.g. on logout or language change).
  static void clear() {
    _etags.clear();
    _responses.clear();
  }
}
