import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/government/domain/district.dart';
import 'package:yathri/features/government/domain/tamil_nadu.dart';
import 'package:yathri/features/trips/domain/zone.dart';

import '../fixtures.dart';

void main() {
  test('names an area after the nearest known place', () {
    expect(TamilNadu.nameOf(guindy), 'Guindy');
    expect(TamilNadu.nameOf(const Zone(1301, 8022)), 'Guindy NE');
    expect(TamilNadu.nameOf(salem), 'Salem centre');
    expect(TamilNadu.nameOf(const Zone(1162, 7814)), 'Salem, 4 km S');
    expect(TamilNadu.nameOf(Zone.fromLatLng(10.766, 79.843)), startsWith('Nagapattinam district'));
  });

  test('every sample town lies inside the state', () {
    for (final c in TamilNadu.cities) {
      expect(District.of(Zone.fromLatLng(c.lat, c.lng)), isNotNull, reason: c.name);
    }
  });

  group('districts', () {
    test('there are 38, each with a boundary around its own label', () {
      expect(District.all, hasLength(38));
      expect({for (final d in District.all) d.id}, hasLength(38));
      for (final d in District.all) {
        expect(d.contains(d.lat, d.lng), isTrue, reason: d.name);
        expect(District.at(d.lat, d.lng), d, reason: d.name);
      }
    });

    test('places fall in the right one', () {
      String? at(double lat, double lng) => District.of(Zone.fromLatLng(lat, lng))?.name;
      expect(at(13.0418, 80.2341), 'Chennai');
      expect(at(11.0168, 76.9558), 'Coimbatore');
      expect(at(9.9252, 78.1198), 'Madurai');
      expect(at(11.4102, 76.6950), 'Nilgiris');
      expect(at(8.0883, 77.5385), 'Kanniyakumari');
      expect(at(8.9597, 77.3152), 'Tenkasi');
      expect(at(12.6819, 79.9888), 'Chengalpattu');
    });

    test('nowhere outside the state does', () {
      expect(District.of(Zone.fromLatLng(12.97, 77.59)), isNull, reason: 'Bengaluru');
      expect(District.of(Zone.fromLatLng(9.93, 76.27)), isNull, reason: 'Kochi');
      expect(District.of(Zone.fromLatLng(11.0, 81.0)), isNull, reason: 'Bay of Bengal');
    });
  });
}
