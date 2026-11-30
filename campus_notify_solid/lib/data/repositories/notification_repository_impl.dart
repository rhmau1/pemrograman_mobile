import '../../domain/entities/campus_notification.dart';
import '../../domain/repositories/notification_repository.dart';
import '../datasources/local/notification_local_datasource.dart';
import '../models/campus_notification_model.dart';

/// Implementasi NotificationRepository dengan Pola Caching Stale-While-Revalidate (Codelab 11 Step 5)
/// Mempertahankan cache in-memory untuk meminimalkan I/O disk dan latensi decoding JSON.
class NotificationRepositoryImpl implements NotificationRepository {
  NotificationRepositoryImpl({
    required this.localDataSource,
  });

  final NotificationLocalDataSource localDataSource;

  List<CampusNotification>? _activeMemoryCache;
  List<CampusNotification>? _historyMemoryCache;

  @override
  Future<List<CampusNotification>> getActiveNotifications() async {
    // 1. Kembalikan cache memori seketika jika ada (latensi < 1ms)
    if (_activeMemoryCache != null && _activeMemoryCache!.isNotEmpty) {
      // Revalidasi di background
      _revalidateActiveCache();
      return _activeMemoryCache!;
    }

    // 2. Baca dari persistent storage
    final models = await localDataSource.getActiveNotifications();
    _activeMemoryCache = models;
    return models;
  }

  void _revalidateActiveCache() async {
    try {
      final fresh = await localDataSource.getActiveNotifications();
      _activeMemoryCache = fresh;
    } catch (_) {}
  }

  @override
  Future<void> saveActiveNotifications(
    List<CampusNotification> notifications,
  ) async {
    _activeMemoryCache = notifications;
    final models = notifications
        .map((e) => CampusNotificationModel.fromEntity(e))
        .toList();
    await localDataSource.saveActiveNotifications(models);
  }

  @override
  Future<List<CampusNotification>> getReadHistory() async {
    if (_historyMemoryCache != null && _historyMemoryCache!.isNotEmpty) {
      _revalidateHistoryCache();
      return _historyMemoryCache!;
    }

    final models = await localDataSource.getReadHistory();
    _historyMemoryCache = models;
    return models;
  }

  void _revalidateHistoryCache() async {
    try {
      final fresh = await localDataSource.getReadHistory();
      _historyMemoryCache = fresh;
    } catch (_) {}
  }

  @override
  Future<void> saveReadHistory(List<CampusNotification> history) async {
    _historyMemoryCache = history;
    final models = history
        .map((e) => CampusNotificationModel.fromEntity(e))
        .toList();
    await localDataSource.saveReadHistory(models);
  }

  @override
  Future<void> clearActiveNotifications() async {
    _activeMemoryCache = [];
    await localDataSource.clearActiveNotifications();
  }

  @override
  Future<void> clearReadHistory() async {
    _historyMemoryCache = [];
    await localDataSource.clearReadHistory();
  }
}
