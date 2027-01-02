import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ortists/core/api/api_exception.dart';
import 'package:ortists/core/auth/session.dart';
import 'package:ortists/data/models/commerce.dart';
import 'package:ortists/data/models/profile.dart';
import 'package:ortists/data/repositories/commerce_repository.dart';
import 'package:ortists/data/repositories/profile_repository.dart';
import 'package:ortists/features/gallery/providers/cart_providers.dart';
import 'package:ortists/features/hiring/canvas_sizes.dart' as hiring;
import 'package:ortists/features/profile/data/canvas_sizes.dart';
import 'package:ortists/features/feed/wall_preview.dart';
import 'package:ortists/features/profile/widgets/response_time_picker.dart';

import '../helpers/fakes.dart';

/// Cart API that answers slowly, so the test can look at the cart before it replies.
class _SlowCommerce extends CommerceRepository {
  _SlowCommerce() : super(Dio());

  final items = <CheckoutItem>[];
  String? refuse;
  final gate = <Future<void>>[];

  Future<void> _wait() => gate.isEmpty ? Future.value() : gate.removeAt(0);

  @override
  Future<Cart> cart() async => Cart(items: [...items]);

  @override
  Future<int> addToCart(String postId) async {
    await _wait();
    if (refuse != null) throw ApiException(refuse!);
    items.add(CheckoutItem(postId: postId, title: 'Server copy', pricePaise: 130000));
    return items.length;
  }

  @override
  Future<void> removeFromCart(String postId) async {
    await _wait();
    if (refuse != null) throw ApiException(refuse!);
    items.removeWhere((i) => i.postId == postId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('view on wall', () {
    test('reads the sizes artists write', () {
      expect(parseArtSize('24x36 in'), (w: 24.0, h: 36.0));
      expect(parseArtSize('24 × 36'), (w: 24.0, h: 36.0));
      expect(parseArtSize('60 x 90 cm')!.w, closeTo(23.6, 0.1));
      expect(parseArtSize('2x3 ft'), (w: 24.0, h: 36.0));
      expect(parseArtSize('A1'), (w: 23.4, h: 33.1));
      expect(parseArtSize('Large'), isNull);
      expect(parseArtSize(null), isNull);
      expect(wallCaption('24x36 in'), 'Shown at its real size, 24 × 36 in');
      expect(wallCaption(null), startsWith('Size not given'));
    });

    test('rooms come from assets/rooms/rooms.json', () async {
      final rooms = await loadRooms();
      expect(rooms, isNotEmpty);
      for (final r in rooms) {
        expect(r.asset, startsWith('assets/rooms/'));
        expect(r.centerY, inInclusiveRange(0, 1));
      }
    });
  });

  group('response time', () {
    test('reads old free text and writes hours or days', () {
      expect(parseResponseTime('Within 24 hours'), (n: 24, unit: ResponseUnit.hours));
      expect(parseResponseTime('2 days'), (n: 2, unit: ResponseUnit.days));
      expect(parseResponseTime('Same day, usually'), (n: 24, unit: ResponseUnit.hours));
      expect(parseResponseTime(null), (n: 24, unit: ResponseUnit.hours));
      expect(formatResponseTime(1, ResponseUnit.days), 'Within 1 day');
      expect(formatResponseTime(6, ResponseUnit.hours), 'Within 6 hours');
    });
  });

  group('custom canvas sizes', () {
    test('come back from the saved prices, standard sizes excluded', () {
      final square = canvasCategories.firstWhere((c) => c.id == 'square');
      final prices = {'square:16x16': 4000, 'square:22x22': 5000, 'square:9x9': 0, 'portrait:20x28': 7000};
      expect(customSizes(prices, square).map((s) => s.label), ['22" × 22"']);
      expect(customSizes(prices, square, includeUnpriced: true).map((s) => s.label), ['9" × 9"', '22" × 22"']);

      // The hire form offers the same extra size to clients
      final hSquare = hiring.canvasCategories.firstWhere((c) => c.id == 'square');
      expect(hiring.customSizes(prices, hSquare).map((s) => '${s.w}x${s.h}'), ['22x22']);
    });
  });

  group('cart responds at once', () {
    late _SlowCommerce api;
    late ProviderContainer c;

    setUp(() async {
      api = _SlowCommerce();
      c = ProviderContainer(
        overrides: [
          commerceRepositoryProvider.overrideWithValue(api),
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(user: testUser)),
          profileRepositoryProvider.overrideWithValue(
            FakeProfileRepository(profile: const Profile(clerkId: 'user_1', agreementVersion: 'v2', phone: '9876543210')),
          ),
        ],
      );
      await c.read(sessionProvider.future);
      await c.read(cartProvider.future);
    });
    tearDown(() => c.dispose());

    test('an added artwork shows before the server answers', () async {
      final answer = Completer<void>();
      api.gate.add(answer.future);
      final adding = c.read(cartProvider.notifier).add('p1', optimistic: const CheckoutItem(postId: 'p1', title: 'Mine'));
      expect(c.read(cartCountProvider), 1); // already counted
      answer.complete();
      await adding;
      await Future<void>.delayed(Duration.zero);
      expect(c.read(cartProvider).value!.items.single.title, 'Server copy'); // refreshed
    });

    test('a refused add or remove is put back', () async {
      api.refuse = 'This artwork was just sold';
      await expectLater(
        c.read(cartProvider.notifier).add('p1', optimistic: const CheckoutItem(postId: 'p1', title: 'A')),
        throwsA(isA<ApiException>()),
      );
      expect(c.read(cartCountProvider), 0);

      api.refuse = null;
      await c.read(cartProvider.notifier).add('p2', optimistic: const CheckoutItem(postId: 'p2', title: 'B'));
      api.refuse = 'Network down';
      await expectLater(c.read(cartProvider.notifier).remove('p2'), throwsA(isA<ApiException>()));
      expect(c.read(cartProvider).value!.contains('p2'), isTrue);
    });
  });
}
