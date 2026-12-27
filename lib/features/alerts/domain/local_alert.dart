import 'package:flutter/foundation.dart';

enum AlertType {
  roadClosure('Road closure'),
  weather('Weather'),
  construction('Construction'),
  festival('Festival'),
  tourism('Tourism');

  const AlertType(this.label);
  final String label;
}

@immutable
class LocalAlert {
  const LocalAlert({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.issuedAt,
    this.expiresAt,
  });

  final String id;
  final AlertType type;
  final String title;
  final String message;
  final DateTime issuedAt;
  final DateTime? expiresAt;

  bool isActive(DateTime now) => expiresAt == null || expiresAt!.isAfter(now);
}

abstract interface class AlertsRepository {
  Stream<List<LocalAlert>> watch();
}

/// Posts alerts to citizens in one region. Only that region's government
/// accounts may.
abstract interface class AlertsPublisher {
  Future<void> publish({
    required AlertType type,
    required String title,
    required String message,
    required DateTime expiresAt,
  });

  Future<void> withdraw(String id);
}

/// Used in local-only mode.
class EmptyAlertsRepository implements AlertsRepository {
  @override
  Stream<List<LocalAlert>> watch() => Stream.value(const []);
}
