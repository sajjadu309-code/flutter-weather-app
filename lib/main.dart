import 'dart:convert';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

// Your OpenWeatherMap API key.
const String apiKey = '815ec0bd19f24738fb8d278294a743f1';
const String defaultCity = 'Karachi';

void main() {
  runApp(const WeatherApp());
}

class WeatherApp extends StatelessWidget {
  const WeatherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Weather App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.transparent,
        textTheme: _poppinsTextTheme(),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7C6CFF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

// ---------------- Models ----------------

class CurrentWeather {
  final String cityName;
  final String country;
  final double temp;
  final double feelsLike;
  final double tempMin;
  final double tempMax;
  final String description;
  final String mainCondition;
  final String icon;
  final int humidity;
  final double windSpeed; // metres per second
  final int pressure; // hPa
  final double visibilityKm;
  final DateTime sunrise;
  final DateTime sunset;

  const CurrentWeather({
    required this.cityName,
    required this.country,
    required this.temp,
    required this.feelsLike,
    required this.tempMin,
    required this.tempMax,
    required this.description,
    required this.mainCondition,
    required this.icon,
    required this.humidity,
    required this.windSpeed,
    required this.pressure,
    required this.visibilityKm,
    required this.sunrise,
    required this.sunset,
  });

  factory CurrentWeather.fromJson(Map<String, dynamic> json) {
    final weather = (json['weather'] as List).first as Map<String, dynamic>;
    final main = json['main'] as Map<String, dynamic>;
    final wind = json['wind'] as Map<String, dynamic>;
    final sys = json['sys'] as Map<String, dynamic>;
    final int timezone = json['timezone'] as int? ?? 0;
    DateTime localTime(int seconds) => DateTime.fromMillisecondsSinceEpoch(
          (seconds + timezone) * 1000,
          isUtc: true,
        );
    return CurrentWeather(
      cityName: json['name'] as String,
      country: sys['country'] as String? ?? '',
      temp: (main['temp'] as num).toDouble(),
      feelsLike: (main['feels_like'] as num).toDouble(),
      tempMin: (main['temp_min'] as num).toDouble(),
      tempMax: (main['temp_max'] as num).toDouble(),
      description: weather['description'] as String,
      mainCondition: weather['main'] as String,
      icon: weather['icon'] as String,
      humidity: main['humidity'] as int,
      windSpeed: (wind['speed'] as num).toDouble(),
      pressure: main['pressure'] as int,
      visibilityKm: ((json['visibility'] as num? ?? 0) / 1000).toDouble(),
      sunrise: localTime(sys['sunrise'] as int),
      sunset: localTime(sys['sunset'] as int),
    );
  }
}

class ForecastDay {
  final DateTime date;
  final String description;
  final String icon;
  final double minTemp;
  final double maxTemp;

  const ForecastDay({
    required this.date,
    required this.description,
    required this.icon,
    required this.minTemp,
    required this.maxTemp,
  });
}

class HourlyForecast {
  final DateTime time;
  final double temp;
  final String icon;

  const HourlyForecast({
    required this.time,
    required this.temp,
    required this.icon,
  });
}

class ForecastData {
  final List<ForecastDay> days;
  final List<HourlyForecast> hourly;

  const ForecastData({required this.days, required this.hourly});

  /// Groups the 3-hourly forecast entries by day (first 5 days, min/max
  /// temperature and the midday icon per day) and takes the next 8 entries
  /// as the hourly strip.
  factory ForecastData.fromJson(Map<String, dynamic> json) {
    final int timezone =
        (json['city'] as Map<String, dynamic>?)?['timezone'] as int? ?? 0;
    final List<dynamic> list = json['list'] as List<dynamic>;

    DateTime localOf(Map<String, dynamic> entry) {
      final int dt = entry['dt'] as int;
      return DateTime.fromMillisecondsSinceEpoch(
        (dt + timezone) * 1000,
        isUtc: true,
      );
    }

    final List<HourlyForecast> hourly = [];
    for (final item in list.take(8)) {
      final entry = item as Map<String, dynamic>;
      final main = entry['main'] as Map<String, dynamic>;
      final weather =
          (entry['weather'] as List).first as Map<String, dynamic>;
      hourly.add(
        HourlyForecast(
          time: localOf(entry),
          temp: (main['temp'] as num).toDouble(),
          icon: weather['icon'] as String,
        ),
      );
    }

    final Map<String, List<Map<String, dynamic>>> byDay = {};
    for (final item in list) {
      final entry = item as Map<String, dynamic>;
      final String key = DateFormat('yyyy-MM-dd').format(localOf(entry));
      byDay.putIfAbsent(key, () => []).add(entry);
    }

    final List<ForecastDay> days = [];
    for (final key in byDay.keys.take(5)) {
      final entries = byDay[key]!;
      double minTemp = double.infinity;
      double maxTemp = double.negativeInfinity;
      Map<String, dynamic>? middayEntry;
      int closestToNoon = 1 << 30;

      for (final entry in entries) {
        final main = entry['main'] as Map<String, dynamic>;
        final double low = (main['temp_min'] as num).toDouble();
        final double high = (main['temp_max'] as num).toDouble();
        if (low < minTemp) minTemp = low;
        if (high > maxTemp) maxTemp = high;

        final int diff = (localOf(entry).hour - 12).abs();
        if (diff < closestToNoon) {
          closestToNoon = diff;
          middayEntry = entry;
        }
      }

      final chosen = middayEntry ?? entries.first;
      final weather =
          (chosen['weather'] as List).first as Map<String, dynamic>;
      final local = localOf(chosen);

      days.add(
        ForecastDay(
          date: DateTime(local.year, local.month, local.day),
          description: weather['description'] as String,
          icon: weather['icon'] as String,
          minTemp: minTemp,
          maxTemp: maxTemp,
        ),
      );
    }
    return ForecastData(days: days, hourly: hourly);
  }
}

// ---------------- API service ----------------

class WeatherService {
  static const String _baseUrl =
      'https://api.openweathermap.org/data/2.5';

  static Future<CurrentWeather> fetchCurrent(String city) async {
    final uri = Uri.parse(
      '$_baseUrl/weather?q=${Uri.encodeComponent(city)}&appid=$apiKey&units=metric',
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode == 200) {
      return CurrentWeather.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    } else if (response.statusCode == 404) {
      throw Exception('City not found');
    } else {
      throw Exception('Failed to load weather (${response.statusCode})');
    }
  }

  static Future<ForecastData> fetchForecast(String city) async {
    final uri = Uri.parse(
      '$_baseUrl/forecast?q=${Uri.encodeComponent(city)}&appid=$apiKey&units=metric',
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode == 200) {
      return ForecastData.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    } else if (response.statusCode == 404) {
      throw Exception('City not found');
    } else {
      throw Exception('Failed to load forecast (${response.statusCode})');
    }
  }
}

// ---------------- Design helpers ----------------

/// Rich three-stop gradient for each weather condition.
List<Color> gradientFor(String mainCondition) {
  switch (mainCondition) {
    case 'Clear':
      // Warm sunset: deep violet -> rose -> peach.
      return const [Color(0xFF3A1C71), Color(0xFFD76D77), Color(0xFFFFAF7B)];
    case 'Rain':
    case 'Drizzle':
    case 'Thunderstorm':
      // Deep stormy teal-blue.
      return const [Color(0xFF0F2027), Color(0xFF203A43), Color(0xFF2C5364)];
    case 'Snow':
      return const [Color(0xFF4A6FA5), Color(0xFF83A4D4), Color(0xFFB6FBFF)];
    case 'Clouds':
      // Cool slate.
      return const [Color(0xFF232526), Color(0xFF414345), Color(0xFF5B6470)];
    default:
      // Haze / Mist / Fog: warm dusty dusk.
      return const [Color(0xFF2C3E50), Color(0xFF7A6A53), Color(0xFFDECBA4)];
  }
}

/// Glow accent colour for each condition, used for the decorative orbs.
Color accentFor(String mainCondition) {
  switch (mainCondition) {
    case 'Clear':
      return const Color(0xFFFFB74D);
    case 'Rain':
    case 'Drizzle':
    case 'Thunderstorm':
      return const Color(0xFF4FC3F7);
    case 'Snow':
      return const Color(0xFFB3E5FC);
    case 'Clouds':
      return const Color(0xFF90A4AE);
    default:
      return const Color(0xFFFFD54F);
  }
}

String iconUrl(String iconCode, {String size = '@2x'}) =>
    'https://openweathermap.org/img/wn/$iconCode$size.png';

String capitalize(String text) {
  if (text.isEmpty) return text;
  return text[0].toUpperCase() + text.substring(1);
}

/// Poppins as the app font.
///
/// google_fonts builds its text theme on the framework's TextTheme class,
/// while this app uses the material_ui package, which has its own
/// TextTheme class — so the Poppins styles are copied across field by
/// field. (TextStyle itself is the same dart:ui class on both sides.)
TextTheme _poppinsTextTheme() {
  final base = GoogleFonts.poppinsTextTheme().apply(
        bodyColor: Colors.white,
        displayColor: Colors.white,
      );
  return TextTheme(
    displayLarge: base.displayLarge,
    displayMedium: base.displayMedium,
    displaySmall: base.displaySmall,
    headlineLarge: base.headlineLarge,
    headlineMedium: base.headlineMedium,
    headlineSmall: base.headlineSmall,
    titleLarge: base.titleLarge,
    titleMedium: base.titleMedium,
    titleSmall: base.titleSmall,
    bodyLarge: base.bodyLarge,
    bodyMedium: base.bodyMedium,
    bodySmall: base.bodySmall,
    labelLarge: base.labelLarge,
    labelMedium: base.labelMedium,
    labelSmall: base.labelSmall,
  );
}

/// Frosted-glass card used all over the app.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.16),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Small uppercase section label, e.g. "HOURLY FORECAST".
class SectionLabel extends StatelessWidget {
  final String text;

  const SectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.4,
        color: Colors.white.withValues(alpha: 0.65),
      ),
    );
  }
}

/// Soft glowing orb that floats over the gradient for depth.
class GlowOrb extends StatelessWidget {
  final double size;
  final Color color;
  final double top;
  final double left;
  final double opacity;

  const GlowOrb({
    super.key,
    required this.size,
    required this.color,
    required this.top,
    required this.left,
    this.opacity = 0.35,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top,
      left: left,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: opacity),
        ),
      ),
    );
  }
}

// ---------------- Screen 1: Home ----------------

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  CurrentWeather? _weather;
  ForecastData? _forecast;
  String _currentCity = defaultCity;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _search(defaultCity);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search(String city) async {
    final query = city.trim();
    if (query.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        WeatherService.fetchCurrent(query),
        WeatherService.fetchForecast(query),
      ]);
      if (!mounted) return;
      setState(() {
        _weather = results[0] as CurrentWeather;
        _forecast = results[1] as ForecastData;
        _currentCity = _weather!.cityName;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().contains('City not found')
          ? 'City not found. Please check the spelling and try again.'
          : 'Could not load weather. Check your internet and try again.';
      setState(() {
        _isLoading = false;
        _error = message;
      });
      if (_weather != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final weather = _weather;
    final List<Color> gradient = weather == null
        ? const [Color(0xFF141E30), Color(0xFF243B55), Color(0xFF2E4A6B)]
        : gradientFor(weather.mainCondition);
    final Color accent =
        weather == null ? const Color(0xFF7C6CFF) : accentFor(weather.mainCondition);

    return Scaffold(
      body: Stack(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 700),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: gradient,
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          GlowOrb(size: 260, color: accent, top: -70, left: -70),
          GlowOrb(size: 200, color: accent, top: 320, left: 260, opacity: 0.22),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                children: [
                  _buildHeader(accent),
                  const SizedBox(height: 14),
                  _buildSearchBar(),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _isLoading && weather == null
                        ? _buildLoadingView()
                        : weather == null
                            ? _buildErrorView()
                            : _buildWeatherView(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(Color accent) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.18),
            ),
          ),
          child: Icon(Icons.location_on, color: accent, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _currentCity,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              Text(
                DateFormat('EEEE, MMM d').format(DateTime.now()),
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: () => _search(_currentCity),
          icon: const Icon(Icons.refresh_rounded, color: Colors.white),
          style: IconButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return GlassCard(
      radius: 28,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
      child: TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        style: const TextStyle(color: Colors.white, fontSize: 15),
        decoration: InputDecoration(
          hintText: 'Search any city...',
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
          prefixIcon: const Icon(Icons.search_rounded, color: Colors.white70),
          suffixIcon: IconButton(
            icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white),
            onPressed: () => _search(_searchController.text),
          ),
          border: InputBorder.none,
        ),
        onSubmitted: _search,
      ),
    );
  }

  Widget _buildLoadingView() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
          SizedBox(height: 20),
          Text(
            'Checking the sky...',
            style: TextStyle(fontSize: 15, color: Colors.white70),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.location_off_rounded,
              size: 48,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            _error ?? 'City not found',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Try another city name.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () => _search(
              _searchController.text.isEmpty
                  ? defaultCity
                  : _searchController.text,
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black87,
              padding:
                  const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
            child: const Text(
              'Try again',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeatherView() {
    final weather = _weather!;
    final forecast = _forecast;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 500),
        child: Column(
          key: ValueKey<String>(weather.cityName),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hero: condition, giant temperature, icon, high/low.
            Center(
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Text(
                      capitalize(weather.description),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Image.network(
                    iconUrl(weather.icon, size: '@4x'),
                    width: 150,
                    height: 150,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.wb_sunny_rounded,
                      size: 120,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    '${weather.temp.round()}°',
                    style: const TextStyle(
                      fontSize: 108,
                      fontWeight: FontWeight.w200,
                      color: Colors.white,
                      height: 0.95,
                      letterSpacing: -3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'H: ${weather.tempMax.round()}°   L: ${weather.tempMin.round()}°',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Feels like ${weather.feelsLike.round()}°',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            // Hourly strip.
            if (forecast != null && forecast.hourly.isNotEmpty) ...[
              const SectionLabel('Hourly forecast'),
              const SizedBox(height: 12),
              SizedBox(
                height: 116,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: forecast.hourly.length,
                  itemBuilder: (context, index) {
                    final hour = forecast.hourly[index];
                    final bool isFirst = index == 0;
                    return Padding(
                      padding: EdgeInsets.only(
                        right: index == forecast.hourly.length - 1 ? 0 : 10,
                      ),
                      child: GlassCard(
                        radius: 20,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: SizedBox(
                          width: 56,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                isFirst
                                    ? 'Now'
                                    : DateFormat('h a').format(hour.time),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isFirst
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Image.network(
                                iconUrl(hour.icon),
                                width: 38,
                                height: 38,
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.cloud,
                                  size: 30,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${hour.temp.round()}°',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 26),
            ],
            // Details grid.
            const SectionLabel('Weather details'),
            const SizedBox(height: 12),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisExtent: 108,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              children: [
                _infoCard(
                  icon: Icons.thermostat_rounded,
                  tint: const Color(0xFFFF8A65),
                  label: 'Feels Like',
                  value: '${weather.feelsLike.round()}°',
                  sub: 'Actual ${weather.temp.round()}°',
                ),
                _infoCard(
                  icon: Icons.water_drop_rounded,
                  tint: const Color(0xFF4FC3F7),
                  label: 'Humidity',
                  value: '${weather.humidity}%',
                  sub: weather.humidity > 60
                      ? 'Sticky air'
                      : 'Comfortable',
                ),
                _infoCard(
                  icon: Icons.air_rounded,
                  tint: const Color(0xFF81C784),
                  label: 'Wind Speed',
                  value:
                      '${(weather.windSpeed * 3.6).toStringAsFixed(1)} km/h',
                  sub: 'Light breeze',
                ),
                _infoCard(
                  icon: Icons.speed_rounded,
                  tint: const Color(0xFFBA68C8),
                  label: 'Pressure',
                  value: '${weather.pressure} hPa',
                  sub: 'Sea level',
                ),
                _infoCard(
                  icon: Icons.visibility_rounded,
                  tint: const Color(0xFFFFD54F),
                  label: 'Visibility',
                  value: '${weather.visibilityKm.toStringAsFixed(1)} km',
                  sub: weather.visibilityKm >= 10
                      ? 'Crystal clear'
                      : 'Reduced view',
                ),
                _sunCard(weather),
              ],
            ),
            const SizedBox(height: 26),
            // 5-day preview.
            if (forecast != null && forecast.days.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const SectionLabel('5-day forecast'),
                  GestureDetector(
                    onTap: () => _openForecast(),
                    child: Text(
                      'See all >',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < forecast.days.length && i < 3; i++)
                      _miniDayRow(
                        forecast.days[i],
                        isLast: i == 2 ||
                            i == forecast.days.length - 1,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
            ],
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _openForecast,
                icon: const Icon(Icons.calendar_month_rounded, size: 20),
                label: const Text(
                  'See 5-Day Forecast',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black87,
                  padding: const EdgeInsets.symmetric(vertical: 17),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                  elevation: 6,
                  shadowColor: Colors.black.withValues(alpha: 0.3),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _openForecast() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ForecastScreen(city: _currentCity),
      ),
    );
  }

  Widget _miniDayRow(ForecastDay day, {required bool isLast}) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 96,
                child: Text(
                  DateFormat('EEEE').format(day.date),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
              Image.network(
                iconUrl(day.icon),
                width: 36,
                height: 36,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.cloud,
                  size: 28,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  capitalize(day.description),
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
              ),
              Text(
                '${day.minTemp.round()}°',
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${day.maxTemp.round()}°',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        if (!isLast)
          Divider(
            height: 1,
            color: Colors.white.withValues(alpha: 0.12),
          ),
      ],
    );
  }

  Widget _infoCard({
    required IconData icon,
    required Color tint,
    required String label,
    required String value,
    required String sub,
  }) {
    return GlassCard(
      radius: 20,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: tint, size: 20),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            sub,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.55),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sunCard(CurrentWeather weather) {
    return GlassCard(
      radius: 20,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: const Color(0xFFFFB74D).withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.wb_sunny_rounded,
              color: Color(0xFFFFB74D),
              size: 20,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Sunrise & Sunset',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            '↑ ${DateFormat('h:mm a').format(weather.sunrise)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            '↓ ${DateFormat('h:mm a').format(weather.sunset)}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- Screen 2: 5-day forecast ----------------

class ForecastScreen extends StatefulWidget {
  final String city;

  const ForecastScreen({super.key, required this.city});

  @override
  State<ForecastScreen> createState() => _ForecastScreenState();
}

class _ForecastScreenState extends State<ForecastScreen> {
  List<ForecastDay>? _days;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadForecast();
  }

  Future<void> _loadForecast() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await WeatherService.fetchForecast(widget.city);
      if (!mounted) return;
      setState(() {
        _days = data.days;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error =
            'Could not load forecast. Check your internet and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(
          widget.city,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
      ),
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF141E30),
                  Color(0xFF243B55),
                  Color(0xFF1B2A4A),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          const GlowOrb(size: 240, color: Color(0xFF7C6CFF), top: -60, left: 220),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    )
                  : _error != null
                      ? _buildErrorView()
                      : _buildForecastList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.cloud_off_rounded,
              size: 48,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            _error ?? 'Could not load forecast',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _loadForecast,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black87,
              padding:
                  const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
            child: const Text(
              'Try again',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForecastList() {
    final days = _days!;
    double weekMin = double.infinity;
    double weekMax = double.negativeInfinity;
    for (final day in days) {
      if (day.minTemp < weekMin) weekMin = day.minTemp;
      if (day.maxTemp > weekMax) weekMax = day.maxTemp;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '5-Day Forecast',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.city,
          style: TextStyle(
            fontSize: 15,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: GlassCard(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ListView.builder(
              itemCount: days.length,
              itemBuilder: (context, index) {
                final day = days[index];
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 86,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  index == 0
                                      ? 'Today'
                                      : DateFormat('EEEE').format(day.date),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  DateFormat('MMM d').format(day.date),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white.withValues(
                                      alpha: 0.65,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Image.network(
                            iconUrl(day.icon),
                            width: 44,
                            height: 44,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.cloud,
                              size: 32,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${day.minTemp.round()}°',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.7),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _TempRangeBar(
                              minTemp: day.minTemp,
                              maxTemp: day.maxTemp,
                              weekMin: weekMin,
                              weekMax: weekMax,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${day.maxTemp.round()}°',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (index != days.length - 1)
                      Divider(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Temperatures shown in °C. Data by OpenWeatherMap.',
          style: TextStyle(
            fontSize: 12,
            color: Colors.white.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }
}

/// Apple Weather-style temperature range bar: a soft track with a
/// gradient fill positioned between the week's coldest and hottest day.
class _TempRangeBar extends StatelessWidget {
  final double minTemp;
  final double maxTemp;
  final double weekMin;
  final double weekMax;

  const _TempRangeBar({
    required this.minTemp,
    required this.maxTemp,
    required this.weekMin,
    required this.weekMax,
  });

  @override
  Widget build(BuildContext context) {
    final double total = weekMax - weekMin;
    int leftFlex = 0;
    int fillFlex = 100;
    int rightFlex = 0;
    if (total > 0) {
      leftFlex = ((minTemp - weekMin) / total * 100).round();
      fillFlex = ((maxTemp - minTemp) / total * 100).round().clamp(1, 100);
      rightFlex = (100 - leftFlex - fillFlex).clamp(0, 100);
    }
    return Container(
      height: 6,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          if (leftFlex > 0) Expanded(flex: leftFlex, child: const SizedBox()),
          Expanded(
            flex: fillFlex,
            child: Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF4FC3F7), Color(0xFFFFD54F), Color(0xFFFF8A65)],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          if (rightFlex > 0)
            Expanded(flex: rightFlex, child: const SizedBox()),
        ],
      ),
    );
  }
}
