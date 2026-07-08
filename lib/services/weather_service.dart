import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

class WeatherService {
  
  // Función para obtener los datos
  Future<Map<String, dynamic>?> getGolfWeather() async {
    final url = Uri.parse('https://api.open-meteo.com/v1/forecast?latitude=13.67&longitude=-89.28&current_weather=true');
    
    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final current = data['current_weather'];
        
        final temp = current['temperature'].round();
        final windSpeed = current['windspeed']; // En km/h
        final windDirDegrees = current['winddirection'];
        
        return {
          'temp': temp,
          'wind_speed': windSpeed,
          'wind_direction': _getWindDirection(windDirDegrees),
          'icon': _getWeatherIcon(current['weathercode'])
        };
      }
    } catch (e) {
      debugPrint("Error obteniendo el clima: $e");
    }
    return null;
  }

  // Traductor de Grados a Dirección
  String _getWindDirection(double degrees) {
    if (degrees >= 337.5 || degrees < 22.5) return 'N ⬆️';
    if (degrees >= 22.5 && degrees < 67.5) return 'NE ↗️';
    if (degrees >= 67.5 && degrees < 112.5) return 'E ➡️';
    if (degrees >= 112.5 && degrees < 157.5) return 'SE ↘️';
    if (degrees >= 157.5 && degrees < 202.5) return 'S ⬇️';
    if (degrees >= 202.5 && degrees < 247.5) return 'SO ↙️';
    if (degrees >= 247.5 && degrees < 292.5) return 'O ⬅️';
    if (degrees >= 292.5 && degrees < 337.5) return 'NO ↖️';
    return '';
  }

  // Traductor de Código a Ícono
  String _getWeatherIcon(int code) {
    if (code == 0) return "☀️";
    if (code >= 1 && code <= 3) return "⛅";
    if (code >= 45 && code <= 48) return "🌫️";
    if (code >= 51 && code <= 67) return "🌧️";
    if (code >= 71) return "⛈️";
    return "🌤️";
  }
}