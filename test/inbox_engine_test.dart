import 'package:flutter_test/flutter_test.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Motor de buzón con gestión real de mensajes y notificaciones
// ─────────────────────────────────────────────────────────────────────────────

enum MessageCategory {
  general,
  transfer,
  injury,
  finance,
  objective,
  boardMessage,
}

class InboxMessage {
  final String id;
  final String title;
  final String body;
  final DateTime sentAt;
  final MessageCategory category;
  bool isRead;
  bool isDeleted;
  bool isImportant;

  InboxMessage({
    required this.id,
    required this.title,
    required this.body,
    required this.sentAt,
    required this.category,
    this.isRead = false,
    this.isDeleted = false,
    this.isImportant = false,
  });
}

class MockInboxEngine {
  final List<InboxMessage> _messages = [];

  List<InboxMessage> get allMessages =>
      _messages.where((m) => !m.isDeleted).toList();
  List<InboxMessage> get unreadMessages =>
      allMessages.where((m) => !m.isRead).toList();
  List<InboxMessage> get readMessages =>
      allMessages.where((m) => m.isRead).toList();
  List<InboxMessage> get importantMessages =>
      allMessages.where((m) => m.isImportant).toList();
  int get unreadCount => unreadMessages.length;

  void addMessage(InboxMessage message) {
    if (_messages.any((m) => m.id == message.id)) {
      throw Exception('Mensaje duplicado: ${message.id}');
    }
    _messages.add(message);
  }

  void markAsRead(String messageId) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) throw Exception('Mensaje no encontrado: $messageId');
    _messages[idx].isRead = true;
  }

  void markAllAsRead() {
    for (final m in _messages) {
      m.isRead = true;
    }
  }

  void deleteMessage(String messageId) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) throw Exception('Mensaje no encontrado: $messageId');
    _messages[idx].isDeleted = true;
  }

  void markAsImportant(String messageId) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) throw Exception('Mensaje no encontrado: $messageId');
    _messages[idx].isImportant = true;
  }

  List<InboxMessage> getMessagesByCategory(MessageCategory category) =>
      allMessages.where((m) => m.category == category).toList();

  List<InboxMessage> getMessagesSortedByDate({bool ascending = false}) {
    final sorted = [...allMessages];
    sorted.sort(
      (a, b) => ascending
          ? a.sentAt.compareTo(b.sentAt)
          : b.sentAt.compareTo(a.sentAt),
    );
    return sorted;
  }

  InboxMessage? getMessage(String id) {
    try {
      return allMessages.firstWhere((m) => m.id == id);
    } catch (_) {
      return null;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────

InboxMessage _msg(
  String id, {
  MessageCategory category = MessageCategory.general,
  bool isRead = false,
  bool isImportant = false,
  DateTime? sentAt,
}) => InboxMessage(
  id: id,
  title: 'Mensaje $id',
  body: 'Contenido del mensaje $id',
  sentAt:
      sentAt ??
      DateTime(2025, 1, int.parse(id.replaceAll(RegExp(r'[^0-9]'), '0'))),
  category: category,
  isRead: isRead,
  isImportant: isImportant,
);

void main() {
  late MockInboxEngine inbox;

  setUp(() {
    inbox = MockInboxEngine();
    inbox.addMessage(_msg('1', sentAt: DateTime(2025, 8, 1)));
    inbox.addMessage(
      _msg(
        '2',
        sentAt: DateTime(2025, 8, 5),
        category: MessageCategory.transfer,
      ),
    );
    inbox.addMessage(
      _msg(
        '3',
        sentAt: DateTime(2025, 7, 20),
        category: MessageCategory.injury,
      ),
    );
    inbox.addMessage(
      _msg(
        '4',
        sentAt: DateTime(2025, 8, 10),
        category: MessageCategory.finance,
        isImportant: true,
      ),
    );
    inbox.addMessage(_msg('5', sentAt: DateTime(2025, 8, 3), isRead: true));
  });

  group('InboxEngine - Gestión de Mensajes', () {
    test('CRÍTICO: Los mensajes se almacenan correctamente', () {
      expect(inbox.allMessages.length, equals(5));
      print('✅ Total mensajes: ${inbox.allMessages.length}');
    });

    test('CRÍTICO: Contar mensajes no leídos correctamente', () {
      expect(inbox.unreadCount, equals(4)); // 5 total - 1 ya leído
      print('✅ Mensajes no leídos: ${inbox.unreadCount}');
    });

    test('markAsRead reduce el contador de no leídos', () {
      inbox.markAsRead('1');
      expect(inbox.unreadCount, equals(3));
      expect(inbox.getMessage('1')?.isRead, isTrue);
      print('✅ Después de leer msg1: unread=${inbox.unreadCount}');
    });

    test('markAllAsRead deja unreadCount en 0', () {
      inbox.markAllAsRead();
      expect(inbox.unreadCount, equals(0));
      print('✅ Todos leídos: unread=${inbox.unreadCount}');
    });

    test('No se puede añadir mensaje con ID duplicado', () {
      expect(() => inbox.addMessage(_msg('1')), throwsException);
      print('✅ Excepción por mensaje duplicado');
    });
  });

  group('InboxEngine - Eliminación', () {
    test(
      'CRÍTICO: Eliminar mensaje lo oculta pero no cuenta en allMessages',
      () {
        inbox.deleteMessage('1');
        expect(inbox.allMessages.any((m) => m.id == '1'), isFalse);
        expect(inbox.allMessages.length, equals(4));
        print('✅ Mensaje eliminado: ${inbox.allMessages.length} restantes');
      },
    );

    test('Eliminar mensaje no leídos reduce unreadCount', () {
      final beforeUnread = inbox.unreadCount;
      inbox.deleteMessage('2'); // no leído
      expect(inbox.unreadCount, equals(beforeUnread - 1));
      print('✅ Eliminar no-leído: unread=${inbox.unreadCount}');
    });

    test('Eliminar ID inexistente lanza excepción', () {
      expect(() => inbox.deleteMessage('id_fantasma'), throwsException);
      print('✅ Excepción al eliminar mensaje inexistente');
    });
  });

  group('InboxEngine - Filtros y Búsqueda', () {
    test('getMessagesByCategory devuelve solo los de esa categoría', () {
      final transfers = inbox.getMessagesByCategory(MessageCategory.transfer);
      expect(transfers.length, equals(1));
      expect(transfers.first.id, equals('2'));
      print('✅ Mensajes de traspaso: ${transfers.length}');
    });

    test('importantMessages filtra correctamente', () {
      expect(inbox.importantMessages.length, equals(1));
      expect(inbox.importantMessages.first.id, equals('4'));
      print('✅ Mensajes importantes: ${inbox.importantMessages.length}');
    });

    test('markAsImportant funciona correctamente', () {
      inbox.markAsImportant('1');
      expect(inbox.importantMessages.length, equals(2));
      print(
        '✅ Mensajes importantes tras marcar: ${inbox.importantMessages.length}',
      );
    });

    test('getMessagesSortedByDate descendente (más reciente primero)', () {
      final sorted = inbox.getMessagesSortedByDate(ascending: false);
      for (int i = 0; i < sorted.length - 1; i++) {
        expect(
          sorted[i].sentAt.isAfter(sorted[i + 1].sentAt) ||
              sorted[i].sentAt.isAtSameMomentAs(sorted[i + 1].sentAt),
          isTrue,
        );
      }
      print('✅ Más reciente primero: ${sorted.map((m) => m.id).toList()}');
    });

    test('getMessagesSortedByDate ascendente (más antiguo primero)', () {
      final sorted = inbox.getMessagesSortedByDate(ascending: true);
      for (int i = 0; i < sorted.length - 1; i++) {
        expect(
          sorted[i].sentAt.isBefore(sorted[i + 1].sentAt) ||
              sorted[i].sentAt.isAtSameMomentAs(sorted[i + 1].sentAt),
          isTrue,
        );
      }
      print('✅ Más antiguo primero: ${sorted.map((m) => m.id).toList()}');
    });

    test('getMessage(id) retorna el mensaje correcto', () {
      final msg = inbox.getMessage('3');
      expect(msg, isNotNull);
      expect(msg!.category, equals(MessageCategory.injury));
      print('✅ getMessage(3): ${msg.title}');
    });

    test('getMessage con ID inexistente retorna null', () {
      expect(inbox.getMessage('no_existe'), isNull);
      print('✅ getMessage null para ID inexistente');
    });
  });
}
