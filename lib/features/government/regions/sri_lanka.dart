import '../../../core/utils/local_clock.dart';
import '../domain/region_config.dart';

const sriLanka = RegionConfig(
  country: 'Sri Lanka',
  region: RegionConfig.national,
  geoJson: 'assets/regions/sri-lanka.geojson',
  levels: [AreaLevel('province', 'provinces'), AreaLevel('district', 'districts')],
  bounds: (south: 5.92, west: 79.65, north: 9.84, east: 81.9),
  defaultZoom: 7.5,
  clock: LocalClock(Duration(hours: 5, minutes: 30), 'Sri Lankan time'),
  locale: 'en',
  currency: Currency('LKR', 'Rs'),
  advisoryExample: 'Galle Road closed near Kollupitiya junction',
);
