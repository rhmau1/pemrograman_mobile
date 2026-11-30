import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../domain/repositories/auth_repository.dart';
import '../../../domain/repositories/token_repository.dart';

/// Kebijakan Caching Jaringan (Codelab 11 Step 5)
enum CachePolicy {
  cacheFirst,
  networkFirst,
  staleWhileRevalidate,
  cacheOnly,
}

/// Penyimpanan Cache Sederhana dalam Memori dengan TTL
class SimpleHttpCacheStorage {
  final Map<String, _CacheEntry> _cache = {};

  void set(String key, dynamic data, {Duration maxAge = const Duration(minutes: 5)}) {
    _cache[key] = _CacheEntry(
      data: data,
      expiresAt: DateTime.now().add(maxAge),
    );
  }

  dynamic get(String key) {
    final entry = _cache[key];
    if (entry == null) return null;
    if (DateTime.now().isAfter(entry.expiresAt)) {
      _cache.remove(key);
      return null;
    }
    return entry.data;
  }

  void clear() => _cache.clear();
}

class _CacheEntry {
  final dynamic data;
  final DateTime expiresAt;

  _CacheEntry({required this.data, required this.expiresAt});
}

/// Custom Interceptor untuk Retry Otomatis pada Kesalahan Jaringan Sementara
class DioRetryInterceptor extends Interceptor {
  DioRetryInterceptor({
    required this.dio,
    this.retries = 3,
    this.retryDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 5),
    ],
  });

  final Dio dio;
  final int retries;
  final List<Duration> retryDelays;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final extra = err.requestOptions.extra;
    final retryCount = extra['retry_count'] as int? ?? 0;

    // Hanya retry untuk network timeout atau status 5xx
    final shouldRetry = (err.type == DioExceptionType.connectionTimeout ||
            err.type == DioExceptionType.receiveTimeout ||
            err.type == DioExceptionType.connectionError ||
            (err.response?.statusCode != null &&
                err.response!.statusCode! >= 500 &&
                err.response!.statusCode! < 600)) &&
        retryCount < retries;

    if (shouldRetry) {
      final delayIndex = retryCount < retryDelays.length
          ? retryCount
          : retryDelays.length - 1;
      await Future.delayed(retryDelays[delayIndex]);

      extra['retry_count'] = retryCount + 1;
      try {
        final response = await dio.fetch(err.requestOptions..extra = extra);
        return handler.resolve(response);
      } catch (retryErr) {
        if (retryErr is DioException) {
          return handler.next(retryErr);
        }
      }
    }

    return handler.next(err);
  }
}

/// Custom Interceptor untuk Caching Jaringan (Stale-While-Revalidate)
class DioCacheInterceptor extends Interceptor {
  DioCacheInterceptor({
    required this.storage,
    this.policy = CachePolicy.staleWhileRevalidate,
  });

  final SimpleHttpCacheStorage storage;
  final CachePolicy policy;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.method.toUpperCase() == 'GET') {
      final cacheKey = options.uri.toString();
      final cachedData = storage.get(cacheKey);

      if (cachedData != null) {
        if (policy == CachePolicy.cacheFirst ||
            policy == CachePolicy.staleWhileRevalidate) {
          debugPrint('[DioCache] Serving from cache: $cacheKey');
          return handler.resolve(
            Response(
              requestOptions: options,
              data: cachedData,
              statusCode: 200,
              statusMessage: 'OK (From Cache)',
            ),
          );
        }
      }
    }
    return handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (response.requestOptions.method.toUpperCase() == 'GET' &&
        response.statusCode == 200 &&
        response.data != null) {
      final cacheKey = response.requestOptions.uri.toString();
      storage.set(cacheKey, response.data);
    }
    return handler.next(response);
  }
}

/// Dio dengan konfigurasi performa (Timeout, Gzip Compression, Retry, Caching, Auth Refresh)
Dio buildApiClient(
  TokenRepository tokenRepository,
  AuthRepository authRepository, {
  void Function()? onSessionExpired,
}) {
  final dio = Dio(BaseOptions(
    baseUrl: 'https://reqres.in/api',
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 10),
    headers: {
      'Accept-Encoding': 'gzip, deflate',
      'Accept': 'application/json',
    },
  ));

  final cacheStorage = SimpleHttpCacheStorage();

  // 1. Logging / Retry Interceptor
  dio.interceptors.add(DioRetryInterceptor(dio: dio));

  // 2. Cache Interceptor
  dio.interceptors.add(DioCacheInterceptor(
    storage: cacheStorage,
    policy: CachePolicy.staleWhileRevalidate,
  ));

  // 3. Auth & Refresh Interceptor
  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) async {
      final access = await tokenRepository.getAccessToken();
      if (access != null) {
        options.headers['Authorization'] = 'Bearer $access';
      }
      handler.next(options);
    },
    onError: (e, handler) async {
      final alreadyRetried = e.requestOptions.extra['retried'] == true;
      if (e.response?.statusCode == 401 && !alreadyRetried) {
        final refresh = await tokenRepository.getRefreshToken();
        if (refresh == null) return handler.next(e);
        try {
          final renewed = await authRepository.refresh(refresh);
          await tokenRepository.saveTokens(access: renewed, refresh: refresh);
          final retry = await dio.fetch(
            e.requestOptions
              ..headers['Authorization'] = 'Bearer $renewed'
              ..extra['retried'] = true,
          );
          return handler.resolve(retry);
        } catch (_) {
          await tokenRepository.clear();
          onSessionExpired?.call();
        }
      }
      handler.next(e);
    },
  ));

  return dio;
}
