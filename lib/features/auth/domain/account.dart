import 'package:flutter/foundation.dart';

/// Who is using the citizen app: a Google account, or a guest who has given
/// no details at all.
@immutable
class Account {
  const Account({required this.uid, required this.name, required this.email, this.photoUrl}) : isGuest = false;

  const Account.guest()
      : uid = '',
        name = '',
        email = '',
        photoUrl = null,
        isGuest = true;

  /// The Firebase uid. Empty for a guest, whose temporary session may not have
  /// started yet.
  final String uid;
  final String name;
  final String email;
  final String? photoUrl;
  final bool isGuest;

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  /// One or two letters for when there is no photo.
  String get initials {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return email.isEmpty ? '' : email[0].toUpperCase();
    return [words.first, if (words.length > 1) words.last].map((w) => String.fromCharCode(w.runes.first)).join().toUpperCase();
  }

  @override
  bool operator ==(Object other) =>
      other is Account &&
      other.uid == uid &&
      other.name == name &&
      other.email == email &&
      other.photoUrl == photoUrl &&
      other.isGuest == isGuest;

  @override
  int get hashCode => Object.hash(uid, name, email, photoUrl, isGuest);
}
