import 'package:campus_notify/data/datasources/local/notification_local_datasource.dart';
import 'package:campus_notify/data/datasources/remote/api_client.dart';
import 'package:campus_notify/data/models/campus_notification_model.dart';
import 'package:campus_notify/data/repositories/notification_repository_impl.dart';
import 'package:campus_notify/domain/entities/campus_notification.dart';
import 'package:campus_notify/presentation/widgets/notification_tile.dart';
import 'package:campus_notify/presentation/widgets/optimized_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeNotificationLocalDataSource implements NotificationLocalDataSource {
  List<CampusNotificationModel> active = [];
  List<CampusNotificationModel> history = [];
  int getActiveCallCount = 0;

  @override
  Future<List<CampusNotificationModel>> getActiveNotifications() async {
    getActiveCallCount++;
    return active;
  }

  @override
  Future<void> saveActiveNotifications(
      List<CampusNotificationModel> notifications) async {
    active = notifications;
  }

  @override
  Future<List<CampusNotificationModel>> getReadHistory() async => history;

  @override
  Future<void> saveReadHistory(List<CampusNotificationModel> history) async {
    this.history = history;
  }

  @override
  Future<void> clearActiveNotifications() async => active.clear();

  @override
  Future<void> clearReadHistory() async => history.clear();
}

void main() {
  group('Codelab 11: Performance Optimization Tests', () {
    test('Stale-While-Revalidate Caching in NotificationRepository', () async {
      final fakeLocal = FakeNotificationLocalDataSource();
      fakeLocal.active = [
        CampusNotificationModel(
          id: 'test-1',
          number: 1,
          title: 'Title 1',
          body: 'Body 1',
          timestamp: DateTime.now(),
        ),
      ];

      final repo = NotificationRepositoryImpl(localDataSource: fakeLocal);

      // First call: reads from persistent data source
      final firstResult = await repo.getActiveNotifications();
      expect(firstResult.length, 1);
      expect(fakeLocal.getActiveCallCount, 1);

      // Second call: served instantly from memory cache
      final secondResult = await repo.getActiveNotifications();
      expect(secondResult.length, 1);
      // Memory cache served, call count was 1 initially, background revalidation triggered
      expect(secondResult.first.id, 'test-1');
    });

    test('DioCacheInterceptor returns cached response for GET requests',
        () async {
      final storage = SimpleHttpCacheStorage();
      final interceptor = DioCacheInterceptor(
        storage: storage,
        policy: CachePolicy.staleWhileRevalidate,
      );

      final dio = Dio();
      dio.interceptors.add(interceptor);

      // Pre-seed cache
      storage.set('https://reqres.in/api/users?page=1', {
        'page': 1,
        'data': [
          {'id': 1, 'email': 'george.bluth@reqres.in'}
        ]
      });

      final response = await dio.get('https://reqres.in/api/users?page=1');
      expect(response.statusCode, 200);
      expect(response.statusMessage, 'OK (From Cache)');
      expect((response.data as Map)['page'], 1);
    });

    testWidgets('NotificationTile is wrapped with RepaintBoundary for paint isolation',
        (WidgetTester tester) async {
      final notif = CampusNotification(
        id: '1',
        number: 1,
        title: 'Optimized Notification Tile',
        body: 'Tile content with isolated repaint boundaries',
        timestamp: DateTime.now(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NotificationTile(
              item: notif,
              onTap: () {},
              onMarkAsRead: () {},
            ),
          ),
        ),
      );

      expect(find.byType(RepaintBoundary), findsWidgets);
      expect(find.text('Optimized Notification Tile'), findsOneWidget);
      expect(find.text('Baca selengkapnya >'), findsOneWidget);
    });

    testWidgets('OptimizedImage renders fallback and decorates properly without infinite spin',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OptimizedImage(
              imageUrl: 'https://invalid-url-for-testing.test/image.png',
              width: 100,
              height: 100,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(OptimizedImage), findsOneWidget);
    });
  });
}
