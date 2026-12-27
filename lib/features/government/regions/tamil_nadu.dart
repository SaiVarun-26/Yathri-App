import '../../../core/utils/local_clock.dart';
import '../domain/region_config.dart';

const tamilNadu = RegionConfig(
  country: 'India',
  region: 'Tamil Nadu',
  geoJson: 'assets/regions/india_tamil-nadu.geojson',
  levels: [AreaLevel('district', 'districts')],
  bounds: (south: 8.07, west: 76.23, north: 13.57, east: 80.35),
  defaultZoom: 7,
  clock: LocalClock(Duration(hours: 5, minutes: 30), 'Indian time'),
  locale: 'en_IN',
  currency: Currency('INR', '₹'),
  advisoryExample: 'Anna Salai closed near Gemini flyover',
);
