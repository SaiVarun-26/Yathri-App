import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/core/utils/local_clock.dart';
import 'package:yathri/features/government/data/region_loader.dart';
import 'package:yathri/features/government/domain/portal_access.dart';
import 'package:yathri/features/government/domain/region.dart';
import 'package:yathri/features/government/domain/region_config.dart';
import 'package:yathri/features/government/regions/regions.dart';
import 'package:yathri/features/government/regions/sri_lanka.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';
import 'package:yathri/features/trips/domain/zone.dart';

import '../fixtures.dart';

void main() {
  // Every client, present and future, has to pass these.
  for (final config in Regions.all) {
    group(config.name, () {
      late Region region;
      setUpAll(() async => region = await loadRegion(config));

      test('has an id the database accepts, shared with no other region', () {
        expect(config.id, matches(RegExp(r'^[a-z-]+(_[a-z-]+)?$')));
        expect(Regions.all.where((r) => r.id == config.id), hasLength(1));
        expect(config.dataPath, 'regions/${config.id}');
      });

      test('keeps to clocks the database rules allow', () {
        expect(config.clock.utcOffset.inMinutes % 30, 0);
      });

      test('has boundaries around its own labels, inside its bounds', () {
        expect({for (final a in region.areas) a.id}, hasLength(region.areas.length));
        for (final a in region.areas) {
          expect(a.contains(a.lat, a.lng), isTrue, reason: a.name);
          expect(region.at(a.lat, a.lng)?.atLevel(a.level), a, reason: a.name);
          final (b, box) = (a.bounds, config.bounds);
          expect(b.south >= box.south && b.north <= box.north, isTrue, reason: a.name);
          expect(b.west >= box.west && b.east <= box.east, isTrue, reason: a.name);
        }
      });

      test('has every level, each area inside a larger one', () {
        for (final a in region.areas) {
          expect(a.parent?.level, a.level == 0 ? null : a.level - 1, reason: a.name);
          expect(region.childrenOf(a).isEmpty, a.level == config.levels.length - 1, reason: a.name);
        }
      });

      test('has its towns on its own land', () {
        expect(region.cities, isNotEmpty);
        for (final c in region.cities) {
          expect(region.of(Zone.fromLatLng(c.lat, c.lng)), isNotNull, reason: c.name);
        }
        for (final l in region.localities) {
          expect(region.of(Zone.fromLatLng(l.lat, l.lng)), isNotNull, reason: l.name);
        }
      });

      test('shares no place with another region', () async {
        for (final other in Regions.all.where((r) => r != config)) {
          final there = await loadRegion(other);
          for (final a in region.areas) {
            expect(there.at(a.lat, a.lng), isNull, reason: '${a.name} is in ${other.name} too');
          }
        }
      });
    });
  }

  group('Tamil Nadu', () {
    late Region region;
    setUpAll(() async => region = await loadRegion(tamilNadu));

    test('has its 38 districts and nothing between them and the state', () {
      expect([for (final l in tamilNadu.levels) l.one], ['district']);
      expect(region.smallest, hasLength(38));
      expect(region.childrenOf(null), region.smallest);
    });

    test('names an area after the nearest known place', () {
      expect(region.nameOf(guindy), 'Guindy');
      expect(region.nameOf(const Zone(1301, 8022)), 'Guindy NE');
      expect(region.nameOf(salem), 'Salem centre');
      expect(region.nameOf(const Zone(1162, 7814)), 'Salem, 4 km S');
      expect(region.nameOf(Zone.fromLatLng(10.766, 79.843)), startsWith('Nagapattinam district'));
    });

    test('places fall in the right district', () {
      String? at(double lat, double lng) => region.of(Zone.fromLatLng(lat, lng))?.name;
      expect(at(13.0418, 80.2341), 'Chennai');
      expect(at(11.0168, 76.9558), 'Coimbatore');
      expect(at(9.9252, 78.1198), 'Madurai');
      expect(at(11.4102, 76.6950), 'Nilgiris');
      expect(at(8.0883, 77.5385), 'Kanniyakumari');
      expect(at(8.9597, 77.3152), 'Tenkasi');
      expect(at(12.6819, 79.9888), 'Chengalpattu');
    });

    test('nowhere outside the state does', () {
      expect(region.of(bengaluru), isNull);
      expect(region.of(Zone.fromLatLng(9.93, 76.27)), isNull, reason: 'Kochi');
      expect(region.of(Zone.fromLatLng(11.0, 81.0)), isNull, reason: 'Bay of Bengal');
      expect(region.of(Zone.fromLatLng(9.10, 79.73)), isNull, reason: 'Talaimannar');
    });
  });

  group('Sri Lanka', () {
    late Region region;
    setUpAll(() async => region = await loadRegion(sriLanka));

    test('has nine provinces holding 25 districts', () {
      expect([for (final l in sriLanka.levels) l.one], ['province', 'district']);
      expect(region.childrenOf(null), hasLength(9));
      expect(region.smallest, hasLength(25));
      expect([for (final a in region.childrenOf(region.byId('western'))) a.name], ['Colombo', 'Gampaha', 'Kalutara']);
    });

    test('places fall in the right province and district', () {
      (String?, String?) at(double lat, double lng) {
        final a = region.of(Zone.fromLatLng(lat, lng));
        return (a?.parent?.name, a?.name);
      }

      expect(at(6.9344, 79.8428), ('Western', 'Colombo'));
      expect(at(7.2906, 80.6336), ('Central', 'Kandy'));
      expect(at(6.0461, 80.2103), ('Southern', 'Galle'));
      expect(at(9.6685, 80.0074), ('Northern', 'Jaffna'));
      expect(at(8.5778, 81.2289), ('Eastern', 'Trincomalee'));
      expect(at(7.4839, 80.3683), ('North Western', 'Kurunegala'));
      expect(at(8.3122, 80.4131), ('North Central', 'Anuradhapura'));
      expect(at(6.9802, 81.0577), ('Uva', 'Badulla'));
      expect(at(6.6858, 80.4036), ('Sabaragamuwa', 'Ratnapura'));
      expect(at(9.18, 79.42), (null, null)); // Dhanushkodi
    });

    test('names areas and writes numbers its own way', () {
      expect(region.nameOf(Zone.fromLatLng(6.8480, 79.9265)), 'Maharagama');
      expect(region.nameOf(Zone.fromLatLng(6.41, 81.33)), 'Monaragala district, 39 km S');
      expect(sriLanka.count(1234567), '1,234,567');
      expect(tamilNadu.count(1234567), '12,34,567');
    });
  });

  group('an account opens', () {
    PortalAccess access(Map<String, dynamic>? claims) => PortalAccess.of(claims);

    test('the one region its claims name', () {
      expect(access({'role': 'government_admin', 'country': 'India', 'state': 'Tamil Nadu'}).region, tamilNadu);
      expect(access({'role': 'government_admin', 'country': 'Sri Lanka'}).region, sriLanka);
      expect(access({'role': 'government_admin', 'country': 'sri lanka'}).region, sriLanka);
    });

    test('nothing without a government role and a place', () {
      for (final claims in [
        null,
        <String, dynamic>{},
        {'admin': true}, // how access was marked before regions
        {'country': 'Sri Lanka'},
        {'role': 'citizen', 'country': 'Sri Lanka'},
        {'role': 'government_admin'},
        {'role': 'government_admin', 'state': 'Tamil Nadu'},
        {'role': 'government_admin', 'country': 'India', 'state': 7},
      ]) {
        expect(access(claims).region, isNull, reason: '$claims');
        expect(access(claims).place, isNull, reason: '$claims');
      }
    });

    test('nothing for a place without a dashboard, and says which', () {
      final kerala = access({'role': 'government_admin', 'country': 'India', 'state': 'Kerala'});
      expect((kerala.region, kerala.place), (null, 'Kerala, India'));
      final india = access({'role': 'government_admin', 'country': 'India'});
      expect((india.region, india.place), (null, 'India'), reason: 'a country is not each of its states');
      expect(access({'role': 'government_admin', 'country': 'Sri Lanka', 'state': 'Western'}).region, isNull);
    });
  });

  test('a phone knows which region it is in', () async {
    useRegionFiles();
    expect(await RegionLoader.ofZone(guindy), tamilNadu);
    expect(await RegionLoader.ofZone(kandy), sriLanka);
    expect(await RegionLoader.ofZone(bengaluru), isNull);
    expect(await RegionLoader.ofTrip(bengaluru, kandy), sriLanka);
  });

  test('a map that fails to load can be tried again', () async {
    const broken = RegionConfig(
      country: 'Nowhere',
      geoJson: 'assets/regions/nowhere.geojson',
      levels: [AreaLevel('district', 'districts')],
      bounds: (south: 0, west: 0, north: 1, east: 1),
      defaultZoom: 7,
      clock: LocalClock(Duration.zero, 'local time'),
      numberLocale: 'en',
      advisoryExample: '',
    );
    addTearDown(useRegionFiles);
    readRegionFile = (_) async => throw Exception('offline');
    await expectLater(RegionLoader.load(broken), throwsException);
    readRegionFile = (_) async => '{"features":[]}';
    await expectLater(RegionLoader.load(broken), throwsFormatException);
  });
}
