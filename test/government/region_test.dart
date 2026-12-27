import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/core/utils/local_clock.dart';
import 'package:yathri/features/government/data/region_loader.dart';
import 'package:yathri/features/government/domain/officer.dart';
import 'package:yathri/features/government/domain/portal_environment.dart';
import 'package:yathri/features/government/domain/region.dart';
import 'package:yathri/features/government/domain/region_config.dart';
import 'package:yathri/features/government/domain/report_tables.dart';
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

  test('distances and speeds are written in the region\'s units', () {
    expect(tamilNadu.distance(1234.4), '1,234 km');
    expect(tamilNadu.distance(8.46, exact: true), '8.5 km');
    expect(sriLanka.speed(34.4), '34 km/h');
    const miles = RegionConfig(
      country: 'Elsewhere',
      region: RegionConfig.national,
      geoJson: '',
      levels: [],
      bounds: (south: 0, west: 0, north: 1, east: 1),
      defaultZoom: 7,
      clock: LocalClock(Duration.zero, 'local time'),
      locale: 'en',
      currency: Currency('XXX', '¤'),
      units: Units.imperial,
      advisoryExample: '',
    );
    expect(miles.distance(100), '62 mi');
    expect(miles.speed(100), '62 mph');
    expect(ReportTables.months(const [], miles).columns, contains('Average road speed mph'));
  });

  group('an account opens', () {
    const reading = ['dashboard.read', 'analytics.read', 'heatmap.read'];
    Map<String, dynamic> claims(Object? country, Object? region, [Object? permissions = reading]) =>
        {'role': 'government', 'country': country, 'region': region, 'displayName': 'Transport Authority', 'permissions': permissions};
    RegionConfig? region(PortalAccess access) => access is Granted ? access.region : null;

    test('the one region its claims name', () {
      expect(region(PortalAccess.of(claims('India', 'Tamil Nadu'))), tamilNadu);
      expect(region(PortalAccess.of(claims('Sri Lanka', 'National'))), sriLanka);
      expect(region(PortalAccess.of(claims('sri lanka', 'national'))), sriLanka);
    });

    test('with the profile Firebase holds', () {
      final access = PortalAccess.of(claims('India', 'Tamil Nadu'), name: 'S. Kumar', email: 'k@tn.example') as Granted;
      final o = access.officer;
      expect((o.name, o.government, o.country, o.region), ('S. Kumar', 'Transport Authority', 'India', 'Tamil Nadu'));
      expect([for (final p in Permission.values) if (o.can(p)) p.claim], reading);
      expect((PortalAccess.of(claims('India', 'Tamil Nadu'), email: 'k@tn.example') as Granted).officer.name, 'k@tn.example');
    });

    test('nothing without a government role and a complete place', () {
      for (final c in [
        null,
        <String, dynamic>{},
        {'admin': true}, // how access was marked before regions
        {...claims('Sri Lanka', 'National'), 'role': 'citizen'},
        {...claims('Sri Lanka', 'National'), 'role': 'government_admin'},
        {...claims('Sri Lanka', 'National')}..remove('role'),
        claims('Sri Lanka', null),
        claims(null, 'Tamil Nadu'),
        claims('India', 7),
        claims('India', ' '),
      ]) {
        expect(PortalAccess.of(c), isA<NotGovernment>(), reason: '$c');
      }
    });

    test('nothing without permission to read the dashboard', () {
      for (final p in [null, <String>[], ['heatmap.read'], 'dashboard.read', {'dashboard.read': true}]) {
        expect(PortalAccess.of(claims('Sri Lanka', 'National', p)), isA<NotPermitted>(), reason: '$p');
      }
    });

    test('nothing for a place without a dashboard, and says which', () {
      String place(PortalAccess access) => (access as NotSetUp).officer.place;
      expect(place(PortalAccess.of(claims('India', 'Kerala'))), 'Kerala, India');
      expect(place(PortalAccess.of(claims('India', 'National'))), 'India', reason: 'a country is not each of its states');
      expect(PortalAccess.of(claims('Sri Lanka', 'Western')), isA<NotSetUp>());
    });

    test('and says which installation it is', () {
      expect(PortalEnvironment.choose('', release: true), PortalEnvironment.production);
      expect(PortalEnvironment.choose('', release: false), PortalEnvironment.development);
      expect(PortalEnvironment.choose('staging', release: true), PortalEnvironment.staging);
      expect(() => PortalEnvironment.choose('prod', release: true), throwsArgumentError);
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
      region: RegionConfig.national,
      geoJson: 'assets/regions/nowhere.geojson',
      levels: [AreaLevel('district', 'districts')],
      bounds: (south: 0, west: 0, north: 1, east: 1),
      defaultZoom: 7,
      clock: LocalClock(Duration.zero, 'local time'),
      locale: 'en',
      currency: Currency('XXX', '¤'),
      advisoryExample: '',
    );
    addTearDown(useRegionFiles);
    readRegionFile = (_) async => throw Exception('offline');
    await expectLater(RegionLoader.load(broken), throwsException);
    readRegionFile = (_) async => '{"features":[]}';
    await expectLater(RegionLoader.load(broken), throwsFormatException);
  });
}
