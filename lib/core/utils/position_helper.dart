import 'package:flutter/material.dart';

/// Helper para posiciones de jugadores estilo FIFA
class PositionHelper {
  /// POS-FIX: normaliza CUALQUIER formato de posición a la posición general
  /// interna del juego ('portero','defensa','medio','delantero').
  ///
  /// La BD tenía formatos mezclados: seeds en español, cantera y ciclo de vida
  /// en códigos FIFA → el desarrollo posicional y los filtros de tácticas
  /// ignoraban a esos jugadores. Acepta español (cualquier caja), códigos
  /// FIFA y palabras inglesas; ante un valor desconocido devuelve el original
  /// en minúsculas (degradación elegante).
  static const Map<String, String> _generalAliases = {
    // Portero
    'gk': 'portero',
    'por': 'portero',
    'goalkeeper': 'portero',
    'portero': 'portero',
    // Defensa
    'cb': 'defensa',
    'lb': 'defensa',
    'rb': 'defensa',
    'lwb': 'defensa',
    'rwb': 'defensa',
    'dfc': 'defensa',
    'li': 'defensa',
    'ld': 'defensa',
    'def': 'defensa',
    'defender': 'defensa',
    'defensa': 'defensa',
    // Medio
    'cdm': 'medio',
    'cm': 'medio',
    'cam': 'medio',
    'lm': 'medio',
    'rm': 'medio',
    'mc': 'medio',
    'mcd': 'medio',
    'mco': 'medio',
    'med': 'medio',
    'midfielder': 'medio',
    'medio': 'medio',
    // Delantero
    'lw': 'delantero',
    'rw': 'delantero',
    'st': 'delantero',
    'cf': 'delantero',
    'lf': 'delantero',
    'rf': 'delantero',
    'ss': 'delantero',
    'dc': 'delantero',
    'ei': 'delantero',
    'ed': 'delantero',
    'sd': 'delantero',
    'fw': 'delantero',
    'forward': 'delantero',
    'striker': 'delantero',
    'delantero': 'delantero',
  };

  static String normalizeGeneralPosition(String? position) {
    if (position == null || position.trim().isEmpty) return 'medio';
    final key = position.trim().toLowerCase();
    return _generalAliases[key] ?? key;
  }

  /// Mapeo de posiciones específicas a español
  static const Map<String, String> positionToSpanish = {
    // Portero
    'GK': 'POR',

    // Defensas
    'LB': 'LI', // Lateral Izquierdo
    'LWB': 'CAI', // Carrilero Izquierdo
    'CB': 'DFC', // Defensa Central
    'RB': 'LD', // Lateral Derecho
    'RWB': 'CAD', // Carrilero Derecho
    // Mediocentros
    'CDM': 'MCD', // Mediocentro Defensivo
    'CM': 'MC', // Mediocentro
    'CAM': 'MCO', // Mediocentro Ofensivo
    'LM': 'MI', // Medio Izquierdo
    'RM': 'MD', // Medio Derecho
    // Delanteros
    'LW': 'EI', // Extremo Izquierdo
    'RW': 'ED', // Extremo Derecho
    'ST': 'DC', // Delantero Centro
    'CF': 'DC', // Centro Delantero
    'LF': 'SD', // Segundo Delantero
    'RF': 'SD', // Segundo Delantero
  };

  /// Obtiene la abreviatura en español de una posición
  static String getSpanishLabel(String? position) {
    if (position == null || position.isEmpty) return 'N/A';
    return positionToSpanish[position.toUpperCase()] ?? position;
  }

  /// Obtiene el color según la posición específica
  static Color getPositionColor(String? position) {
    if (position == null || position.isEmpty) return const Color(0xFF6B7280);

    final pos = position.toUpperCase();

    // ── Portero ── Naranja/Ámbar
    if (pos == 'GK' || pos == 'POR') {
      return const Color(0xFFF59E0B);
    }

    // ── Defensas ── Azul
    // FIFA codes
    if (['LB', 'LWB', 'CB', 'RB', 'RWB'].contains(pos)) {
      return const Color(0xFF3B82F6);
    }
    // Spanish abbreviations: Cen (CB), Izq (LB/LWB), Der (RB/RWB)
    if ([
      'CEN',
      'IZQ',
      'DER',
      'DEF',
      'DFC',
      'LI',
      'LD',
      'CAI',
      'CAD',
    ].contains(pos)) {
      return const Color(0xFF3B82F6);
    }

    // ── Mediocampistas ── Verde
    // FIFA codes
    if (['CDM', 'CM', 'CAM', 'LM', 'RM'].contains(pos)) {
      return const Color(0xFF10B981);
    }
    // Spanish abbreviations: Def (CDM), Cre (CAM), MC, MCD, MCO, MI, MD
    if (['CRE', 'MC', 'MCD', 'MCO', 'MI', 'MD', 'MED'].contains(pos)) {
      return const Color(0xFF10B981);
    }

    // ── Delanteros ── Rojo
    // FIFA codes
    if (['LW', 'RW', 'ST', 'CF', 'LF', 'RF'].contains(pos)) {
      return const Color(0xFFEF4444);
    }
    // Spanish abbreviations: Del (ST/CF), EI, ED, SD, DC, DEL
    if (['DEL', 'EI', 'ED', 'SD', 'DC'].contains(pos)) {
      return const Color(0xFFEF4444);
    }

    return const Color(0xFF6B7280); // Gris por defecto
  }

  /// Obtiene el color según la posición general (para compatibilidad).
  /// Acepta tanto valores en español como códigos FIFA.
  static Color getGeneralPositionColor(String? position) {
    if (position == null || position.isEmpty) return const Color(0xFF6B7280);

    // Reutilizamos la lógica de etiqueta para normalizar primero
    final label = getGeneralPositionLabel(position);
    switch (label) {
      case 'POR':
        return const Color(0xFFF59E0B); // Naranja
      case 'DEF':
        return const Color(0xFF3B82F6); // Azul
      case 'CEN':
        return const Color(0xFF10B981); // Verde
      case 'DEL':
        return const Color(0xFFEF4444); // Rojo
      default:
        return const Color(0xFF6B7280); // Gris
    }
  }

  /// Obtiene la etiqueta español corta según la posición general.
  /// Acepta tanto valores en español ('portero','defensa','medio','delantero')
  /// como códigos FIFA ('GK','CB','LB','ST', etc.) para evitar que aparezca 'N/A'.
  static String getGeneralPositionLabel(String? position) {
    if (position == null || position.isEmpty) return 'N/A';

    switch (position.toLowerCase()) {
      // Valores en español (formato interno del juego)
      case 'portero':
        return 'POR';
      case 'defensa':
        return 'DEF';
      case 'medio':
        return 'CEN';
      case 'delantero':
        return 'DEL';
      // Códigos FIFA (por si algún jugador se guardó directamente)
      case 'gk':
        return 'POR';
      case 'cb':
      case 'lb':
      case 'rb':
      case 'lwb':
      case 'rwb':
        return 'DEF';
      case 'cdm':
      case 'cm':
      case 'cam':
      case 'lm':
      case 'rm':
        return 'CEN';
      case 'lw':
      case 'rw':
      case 'st':
      case 'cf':
      case 'lf':
      case 'rf':
      case 'ss':
        return 'DEL';
      default:
        return 'N/A';
    }
  }

  /// Obtiene la mejor etiqueta disponible (siempre usa posición general simplificada)
  static String getBestLabel(String? generalPosition, String? detailPosition) {
    return getGeneralPositionLabel(generalPosition);
  }

  /// Obtiene el color según la posición general simplificada (POR/DEF/CEN/DEL).
  static Color getBestColor(String? generalPosition, String? detailPosition) {
    return getGeneralPositionColor(generalPosition);
  }

  // ── Nationality ────────────────────────────────────────────────────────────

  /// Convierte el nombre completo de una nacionalidad al emoji de bandera
  /// o a un código corto de 2-3 letras si el emoji no está disponible.
  /// Esto evita que se muestre el texto truncado en la burbuja del avatar.
  static String nationalityToFlag(String? nationality) {
    if (nationality == null || nationality.isEmpty) return '🏳️';
    const flagMap = <String, String>{
      // Principales ligas europeas + selecciones comunes
      'england': '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
      'spain': '🇪🇸',
      'germany': '🇩🇪',
      'italy': '🇮🇹',
      'france': '🇫🇷',
      'portugal': '🇵🇹',
      'netherlands': '🇳🇱',
      'belgium': '🇧🇪',
      'brazil': '🇧🇷',
      'argentina': '🇦🇷',
      'croatia': '🇭🇷',
      'norway': '🇳🇴',
      'sweden': '🇸🇪',
      'denmark': '🇩🇰',
      'austria': '🇦🇹',
      'switzerland': '🇨🇭',
      'poland': '🇵🇱',
      'ukraine': '🇺🇦',
      'czech republic': '🇨🇿',
      'slovakia': '🇸🇰',
      'hungary': '🇭🇺',
      'serbia': '🇷🇸',
      'turkey': '🇹🇷',
      'greece': '🇬🇷',
      'scotland': '🏴󠁧󠁢󠁳󠁣󠁴󠁿',
      'wales': '🏴󠁧󠁢󠁷󠁬󠁳󠁿',
      'ireland': '🇮🇪',
      'uruguay': '🇺🇾',
      'colombia': '🇨🇴',
      'chile': '🇨🇱',
      'mexico': '🇲🇽',
      'usa': '🇺🇸',
      'canada': '🇨🇦',
      'ghana': '🇬🇭',
      'nigeria': '🇳🇬',
      'senegal': '🇸🇳',
      'morocco': '🇲🇦',
      'egypt': '🇪🇬',
      'cameroon': '🇨🇲',
      'ivory coast': '🇨🇮',
      'south korea': '🇰🇷',
      'japan': '🇯🇵',
      'australia': '🇦🇺',
      'russia': '🇷🇺',
      'slovenia': '🇸🇮',
      'albania': '🇦🇱',
      'romania': '🇷🇴',
      'bulgaria': '🇧🇬',
      'finland': '🇫🇮',
      'north macedonia': '🇲🇰',
      'venezuela': '🇻🇪',
      'paraguay': '🇵🇾',
      'ecuador': '🇪🇨',
      'peru': '🇵🇪',
      'bolivia': '🇧🇴',
      'new zealand': '🇳🇿',
      'czech': '🇨🇿',
    };
    final key = nationality.toLowerCase().trim();
    return flagMap[key] ?? _initials(nationality);
  }

  /// Genera iniciales de hasta 3 letras para nacionalidades sin emoji asignado.
  static String _initials(String nationality) {
    final parts = nationality.trim().split(' ');
    if (parts.length >= 2) {
      return (parts[0][0] + parts[1][0]).toUpperCase();
    }
    final n = nationality.trim();
    return n.length >= 3 ? n.substring(0, 3).toUpperCase() : n.toUpperCase();
  }
}
