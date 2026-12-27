import '../domain/region_config.dart';
import 'sri_lanka.dart';
import 'tamil_nadu.dart';

/// Every government client. To add one, write its config, build its GeoJSON
/// file and list it here.
abstract final class Regions {
  static const all = <RegionConfig>[tamilNadu, sriLanka];

  static RegionConfig? byId(String id) {
    for (final r in all) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// "Tamil Nadu or Sri Lanka", for sentences.
  static String get names {
    final list = [for (final r in all) r.name];
    return list.length < 2 ? list.join() : '${list.take(list.length - 1).join(', ')} or ${list.last}';
  }
}
