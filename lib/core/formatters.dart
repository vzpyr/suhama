abstract final class AppFormatters {
  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String scoreOutOfTen(double? score) {
    if (score == null || score <= 0) {
      return '';
    }
    if (score > 10) {
      return (score / 10).toStringAsFixed(1);
    }
    return score.toStringAsFixed(1);
  }

  static String ratingOutOfTen(double? rating) {
    if (rating == null || rating <= 0) {
      return '';
    }
    final double normalized = rating > 10 ? rating / 10 : rating;
    final String fixed = normalized.toStringAsFixed(1);
    final String trimmed = fixed.endsWith('.0')
        ? fixed.substring(0, fixed.length - 2)
        : fixed;
    return '$trimmed/10';
  }

  static String scorePercent(double? score) {
    if (score == null || score <= 0) {
      return '';
    }
    final int value = score <= 10 ? (score * 10).round() : score.round();
    return '$value%';
  }

  static String compactCount(int value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (value >= 1000) {
      final double k = value / 1000;
      return k >= 100 ? '${k.round()}k' : '${k.toStringAsFixed(1)}k';
    }
    return '$value';
  }

  static String runtime(int minutes) {
    if (minutes < 60) {
      return '$minutes min';
    }
    final int hours = minutes ~/ 60;
    final int rem = minutes % 60;
    if (rem == 0) {
      return '$hours h';
    }
    return '$hours h $rem min';
  }

  static String date(DateTime value) {
    final DateTime local = value.toLocal();
    final String month = _months[local.month - 1];
    return '$month ${local.day}, ${local.year}';
  }

  static String fuzzyDate({int? year, int? month, int? day}) {
    if (year == null) {
      return '';
    }
    if (month == null || month < 1 || month > 12) {
      return '$year';
    }
    final String monthName = _months[month - 1];
    if (day == null) {
      return '$monthName $year';
    }
    return '$monthName $day, $year';
  }

  static String countdown(DateTime target) {
    final Duration diff = target.difference(DateTime.now());
    if (diff.isNegative) {
      return 'Aired';
    }
    final int days = diff.inDays;
    final int hours = diff.inHours % 24;
    final int minutes = diff.inMinutes % 60;
    if (days > 0) {
      return '${days}d ${hours}h';
    }
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    return '${minutes}m';
  }

  static String money(num amount) {
    if (amount >= 1000000000) {
      return '\$${(amount / 1000000000).toStringAsFixed(2)}B';
    }
    if (amount >= 1000000) {
      return '\$${(amount / 1000000).toStringAsFixed(1)}M';
    }
    if (amount >= 1000) {
      return '\$${(amount / 1000).round()}k';
    }
    return '\$$amount';
  }

  static String humanizeEnum(String raw) {
    final String cleaned = raw.replaceAll('_', ' ').trim().toLowerCase();
    if (cleaned.isEmpty) {
      return '';
    }
    final String withProper = switch (cleaned) {
      'tv' || 'tv show' || 'tv series' || 'tv shows' => 'TV shows',
      'tv short' => 'TV short',
      'ova' => 'OVA',
      'ona' => 'ONA',
      'one shot' => 'One-shot',
      'releasing' => 'Ongoing',
      'not yet released' => 'Upcoming',
      'hiatus' => 'On hiatus',
      'ended' => 'Ended',
      'finished' => 'Finished',
      'cancelled' => 'Cancelled',
      'ongoing' => 'Ongoing',
      'returning series' => 'Ongoing',
      'light novel' => 'Light novel',
      'web novel' => 'Web novel',
      'visual novel' => 'Visual novel',
      'video game' => 'Video game',
      'side story' => 'Side story',
      'spin off' => 'Spin-off',
      _ => '${cleaned[0].toUpperCase()}${cleaned.substring(1)}',
    };
    return withProper;
  }

  static String sentenceCase(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    return '${trimmed[0].toUpperCase()}${trimmed.substring(1).toLowerCase()}';
  }
}
