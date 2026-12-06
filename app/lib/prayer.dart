import 'package:adhan/adhan.dart';

const cities = {
  'jeddah': ['جدة', 21.4858, 39.1925],
  'makkah': ['مكة', 21.3891, 39.8579],
  'madinah': ['المدينة', 24.5247, 39.5692],
  'riyadh': ['الرياض', 24.7136, 46.6753],
  'dammam': ['الدمام', 26.4207, 50.0888],
  'cairo': ['القاهرة', 30.0444, 31.2357],
};

/// Prayer times for today in the device's local time zone (Umm al-Qura for Saudi, Egyptian method for Cairo).
Map<String, DateTime> todayPrayerTimes(String city) {
  final c = cities[city] ?? cities['jeddah']!;
  final params = city == 'cairo' ? CalculationMethod.egyptian.getParameters() : CalculationMethod.umm_al_qura.getParameters();
  final pt = PrayerTimes.today(Coordinates(c[1] as double, c[2] as double), params);
  return {'fajr': pt.fajr, 'dhuhr': pt.dhuhr, 'asr': pt.asr, 'maghrib': pt.maghrib, 'isha': pt.isha};
}

String hm(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'ص' : 'م'}';
}
