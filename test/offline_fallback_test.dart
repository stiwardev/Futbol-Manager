import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/data/data_manager.dart';
import 'package:futbol_manager/data/firebase/firebase_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // OFFLINE-ONLY: regresiones del modo 100% local tras eliminar Firebase.
  group('FirebaseService (identidad local)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('currentUserId/localUserId son el mismo id persistente', () async {
      final service = FirebaseService();

      expect(service.currentUserId, isNull);
      await service.ensureGuestUserId();

      expect(service.currentUserId, isNotNull);
      expect(service.currentUserId, startsWith('guest_'));
      expect(service.localUserId, service.currentUserId);

      // Determinista: llamar de nuevo no regenera el id.
      await service.ensureGuestUserId();
      expect(service.localUserId, service.currentUserId);
    });

    test('test mode devuelve ids deterministas', () async {
      final service = FirebaseService(testMode: true);
      await service.ensureGuestUserId();

      expect(service.currentUserId, 'test_user');
      expect(service.localUserId, 'test_user');
    });
  });
}
