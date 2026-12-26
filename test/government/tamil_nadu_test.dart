import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/government/domain/tamil_nadu.dart';
import 'package:yathri/features/trips/domain/zone.dart';

import '../fixtures.dart';

void main() {
  test('names an area after the nearest known place', () {
    expect(TamilNadu.nameOf(guindy), 'Guindy');
    expect(TamilNadu.nameOf(const Zone(1301, 8022)), 'Guindy NE');
    expect(TamilNadu.nameOf(salem), 'Salem centre');
    expect(TamilNadu.nameOf(const Zone(1162, 7814)), 'Salem, 4 km S');
  });

  test('assigns areas to cities', () {
    expect(TamilNadu.cityOf(velachery)?.id, 'chennai');
    expect(TamilNadu.cityOf(salem)?.id, 'salem');
    expect(TamilNadu.cityOf(Zone.fromLatLng(12.97, 77.59)), isNull, reason: 'Bengaluru');
  });

  test('every city centre belongs to its own city, inside the state', () {
    for (final c in TamilNadu.cities) {
      expect(TamilNadu.cityOf(Zone.fromLatLng(c.lat, c.lng)), c, reason: c.name);
      expect(c.lat, inInclusiveRange(TamilNadu.south, TamilNadu.north), reason: c.name);
      expect(c.lng, inInclusiveRange(TamilNadu.west, TamilNadu.east), reason: c.name);
    }
  });
}
