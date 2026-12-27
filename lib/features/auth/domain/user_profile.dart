import 'package:flutter/foundation.dart';

import 'account.dart';

/// What FlowAtlas keeps about a signed-in person, at `users/{uid}/profile`.
/// Only that person can read it. It is never part of what governments receive.
@immutable
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.displayName,
    required this.email,
    required this.photoUrl,
    required this.country,
    required this.consent,
    required this.createdAt,
    required this.lastLogin,
  });

  final String uid;
  final String displayName;
  final String email;
  final String? photoUrl;

  /// Two letters, such as "IN".
  final String country;

  /// Whether anonymous trip summaries are shared. A copy, for the person's own
  /// record: the phone decides what is sent, never this.
  final bool consent;

  final DateTime createdAt;
  final DateTime lastLogin;

  /// Null when [json] is not a profile.
  static UserProfile? tryParse(Object? json) {
    if (json is! Map) return null;
    final created = json['createdAt'];
    if (json['uid'] is! String || created is! num) return null;
    DateTime at(Object? ms) => DateTime.fromMillisecondsSinceEpoch((ms is num ? ms : created).toInt());
    return UserProfile(
      uid: json['uid'] as String,
      displayName: json['displayName'] as String? ?? '',
      email: json['email'] as String? ?? '',
      photoUrl: json['photoURL'] as String?,
      country: json['country'] as String? ?? Countries.unknown,
      consent: json['consent'] == true,
      createdAt: at(created),
      lastLogin: at(json['lastLogin']),
    );
  }

  /// The details that come from the Google account.
  static Map<String, Object?> identityOf(Account account) => {
        'uid': account.uid,
        'displayName': account.name,
        'email': account.email,
        'photoURL': account.photoUrl,
      };
}

/// The countries someone can choose as their own.
abstract final class Countries {
  static const unknown = 'ZZ';
  static const names = {'IN': 'India', 'LK': 'Sri Lanka', unknown: 'Another country'};

  static String nameOf(String code) => names[code] ?? names[unknown]!;

  /// The one the phone is set up for, as a first suggestion.
  static String suggestion() {
    final code = PlatformDispatcher.instance.locale.countryCode?.toUpperCase();
    return names.containsKey(code) ? code! : unknown;
  }
}
