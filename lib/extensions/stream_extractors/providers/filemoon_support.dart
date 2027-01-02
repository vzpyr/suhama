part of 'filemoon.dart';

final BigInt _p = BigInt.parse(
  'FFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF',
  radix: 16,
);
final BigInt _n = BigInt.parse(
  'FFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551',
  radix: 16,
);
final BigInt _gx = BigInt.parse(
  '6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296',
  radix: 16,
);
final BigInt _gy = BigInt.parse(
  '4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5',
  radix: 16,
);

typedef _Point = (BigInt, BigInt);

Map<String, String> _mergeHeaders(
  Map<String, String> base,
  Map<String, String> updates,
) {
  final Map<String, String> result = {...base};
  final Set<String> lowerKeys = {
    for (final String key in updates.keys) key.toLowerCase(),
  };
  result.removeWhere(
    (String key, String value) => lowerKeys.contains(key.toLowerCase()),
  );
  result.addAll(updates);
  return result;
}

String _base64Url(List<int> bytes) {
  return base64Url.encode(bytes).replaceAll('=', '');
}

List<int> _decodeBase64Url(String input) {
  String value = input.replaceAll('-', '+').replaceAll('_', '/');
  final int remainder = value.length % 4;
  if (remainder == 2) {
    value += '==';
  } else if (remainder == 3) {
    value += '=';
  }
  return base64.decode(value);
}

List<int> _bigIntToFixed(BigInt value, int length) {
  return hexToBytes(value.toRadixString(16).padLeft(length * 2, '0'));
}

BigInt _bytesToBigInt(List<int> bytes) {
  BigInt value = BigInt.zero;
  for (final int byte in bytes) {
    value = (value << 8) | BigInt.from(byte);
  }
  return value;
}

BigInt _randomScalar(BigInt bound) {
  final Random random = Random.secure();
  while (true) {
    final List<int> bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final BigInt value = _bytesToBigInt(bytes) % bound;
    if (value > BigInt.zero) {
      return value;
    }
  }
}

_Point? _pointAdd(_Point? left, _Point? right) {
  if (left == null) {
    return right;
  }
  if (right == null) {
    return left;
  }
  final BigInt ax = left.$1;
  final BigInt ay = left.$2;
  final BigInt bx = right.$1;
  final BigInt by = right.$2;
  final BigInt lambda;
  if (ax == bx) {
    if ((ay + by) % _p == BigInt.zero) {
      return null;
    }
    lambda =
        ((BigInt.from(3) * ax * ax - BigInt.from(3)) *
            (BigInt.two * ay).modInverse(_p)) %
        _p;
  } else {
    lambda = ((by - ay) * (bx - ax).modInverse(_p)) % _p;
  }
  final BigInt x = (lambda * lambda - ax - bx) % _p;
  final BigInt y = (lambda * (ax - x) - ay) % _p;
  return (x, y);
}

_Point? _scalarMul(BigInt scalar, _Point? point) {
  _Point? result;
  _Point? addend = point;
  BigInt k = scalar;
  while (k > BigInt.zero) {
    if (k.isOdd) {
      result = _pointAdd(result, addend);
    }
    addend = _pointAdd(addend, addend);
    k = k >> 1;
  }
  return result;
}

_Point? _scalarMulBase(BigInt scalar) {
  return _scalarMul(scalar, (_gx, _gy));
}

String _signNonce(BigInt privateKey, String nonce) {
  final List<int> digest = sha256.convert(utf8.encode(nonce)).bytes;
  final BigInt z = _bytesToBigInt(digest) % _n;
  final Random random = Random.secure();
  while (true) {
    final List<int> kBytes = List<int>.generate(32, (_) => random.nextInt(256));
    final BigInt k = (_bytesToBigInt(kBytes) % (_n - BigInt.one)) + BigInt.one;
    final _Point? point = _scalarMulBase(k);
    if (point == null) {
      continue;
    }
    final BigInt r = point.$1 % _n;
    if (r == BigInt.zero) {
      continue;
    }
    final BigInt s = (k.modInverse(_n) * (z + r * privateKey)) % _n;
    if (s == BigInt.zero) {
      continue;
    }
    final List<int> rBytes = _derInteger(r);
    final List<int> sBytes = _derInteger(s);
    final List<int> body = [...rBytes, ...sBytes];
    final List<int> signature = [0x30, body.length, ...body];
    return _base64Url(signature);
  }
}

List<int> _derInteger(BigInt value) {
  String hex = value.toRadixString(16);
  if (hex.length.isOdd) {
    hex = '0$hex';
  }
  List<int> bytes = hexToBytes(hex);
  if ((bytes.first & 0x80) != 0) {
    bytes = [0, ...bytes];
  }
  return [0x02, bytes.length, ...bytes];
}

class _JsonResult {
  const _JsonResult(this.status, this.json);

  final int status;
  final Map<Object?, Object?>? json;

  bool get ok => status >= 200 && status < 300;

  bool get captchaRequired {
    if (status == 428) {
      return true;
    }
    final Object? error = json?['error'];
    return error is String && error.toLowerCase().contains('captcha_required');
  }
}

String _cookieValue(String cookieHeader, String name) {
  for (final String chunk in cookieHeader.split(';')) {
    final int index = chunk.indexOf('=');
    if (index <= 0) {
      continue;
    }
    if (chunk.substring(0, index).trim() == name) {
      return chunk.substring(index + 1).trim();
    }
  }
  return '';
}

String _runtimeSignature(String nonce) {
  final List<int> values = List<int>.filled(32, 0);
  final int length = nonce.length;
  for (int index = 0; index < 32; index++) {
    final int code = length == 0 ? 0 : nonce.codeUnitAt(index % length);
    values[index] = (code + 193 + index * 19) & 255;
  }
  for (int index = 1; index < 32; index++) {
    values[index] = (values[index] + (values[index - 1] ^ 247)) & 255;
  }
  final List<int> rotatedTwo = <int>[
    for (int index = 0; index < 32; index++) values[(index + 2) % 32],
  ];
  final List<int> rotatedTwentySeven = <int>[
    for (int index = 0; index < 32; index++) rotatedTwo[(index + 27) % 32],
  ];
  values.setAll(0, rotatedTwentySeven);
  for (int index = 0; index < 32; index++) {
    values[index] = (values[index] * 65) & 255;
  }
  for (int index = 0; index < 32; index++) {
    values[index] ^= values[(index + 22) % 32];
  }
  for (int index = 0; index < 32; index++) {
    values[index] ^= (36 + index * 235) & 255;
  }
  for (int index = 1; index < 32; index++) {
    values[index] = (values[index] + (values[index - 1] ^ 203)) & 255;
  }
  values.setAll(0, values.reversed.toList());
  final List<int> rotatedTwentyOne = <int>[
    ...values.sublist(21),
    ...values.sublist(0, 21),
  ];
  values.setAll(0, rotatedTwentyOne);
  for (int index = 0; index < 32; index++) {
    values[index] ^= values[(index + 14) % 32];
  }
  for (int index = 0; index < 32; index++) {
    values[index] = (values[index] * 115) & 255;
  }
  for (int index = 0; index < 32; index++) {
    values[index] ^= values[(index + 15) % 32];
  }
  final List<int> reversed = <int>[
    for (int index = 0; index < 32; index++) values[31 - index],
  ];
  values.setAll(0, reversed);
  for (int index = 0; index < 32; index++) {
    values[index] = (values[index] * 239) & 255;
  }
  final List<int> snapshot = List<int>.from(values);
  for (int index = 0; index < 32; index++) {
    values[index] = snapshot[(5 + index * 19) % 32];
  }
  final StringBuffer buffer = StringBuffer();
  for (int index = 0; index < 16; index++) {
    final int value = (values[index] ^ values[index + 16]) & 255;
    buffer.write(value.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

Map<String, Object?> _clientFingerprint(String userAgent, String nonce) {
  final UserAgentProfile profile = UserAgentProfile.parse(userAgent);
  String randomHash() {
    final Random random = Random.secure();
    final List<int> bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return _base64Url(bytes);
  }

  final bool chromium = profile.supportsUserAgentData;
  final int screenWidth = profile.mobile ? 412 : 1920;
  final int screenHeight = profile.mobile ? 915 : 1080;
  return {
    'user_agent': profile.userAgent,
    'pixel_ratio': profile.mobile ? 2 : 1,
    'screen_width': screenWidth,
    'screen_height': screenHeight,
    'color_depth': 24,
    'languages': const ['en-US', 'en'],
    'timezone': 'UTC',
    'hardware_concurrency': 8,
    'touch_points': profile.mobile ? 5 : 0,
    'webgl_vendor': profile.webglVendor,
    'webgl_renderer': profile.webglRenderer,
    'canvas_hash': randomHash(),
    'audio_hash': randomHash(),
    'webgl_params_hash': randomHash(),
    'fonts_hash': randomHash(),
    'codecs_hash': randomHash(),
    'media_devices': 'ai0ao0vi0',
    'pointer_type': profile.mobile ? 'coarse,touch' : 'fine,hover',
    'extra': {'vendor': profile.vendor, 'appVersion': profile.appVersion},
    'platform': profile.platform,
    if (chromium) 'device_memory': 8,
    if (chromium) 'brand_full_versions': profile.brands,
    'environment': {
      'wd': 'missing',
      'gl': 0,
      'pt': 0,
      'pf': profile.platform,
      'ow': screenWidth,
      'oh': profile.mobile ? screenHeight : 1000,
      'av': true,
      'sc': true,
      'rl': 'azfi6gziMZA',
      'rs': _runtimeSignature(nonce),
    },
  };
}

String _clientEntropy(Map<String, Object?> client) {
  final String userAgent = (client['user_agent'] as String? ?? '')
      .toLowerCase();
  final bool firefox =
      userAgent.contains('firefox/') && !userAgent.contains('seamonkey/');
  final Object? brands = client['brand_full_versions'];
  final bool hasChromiumHints = brands is List && brands.isNotEmpty;
  bool present(Object? value) {
    if (value is String) {
      return value.isNotEmpty;
    }
    if (value is num) {
      return value > 0;
    }
    return value != null && value != false;
  }

  final int signals = <Object?>[
    client['canvas_hash'],
    client['audio_hash'],
    client['hardware_concurrency'],
    client['device_memory'],
    client['pointer_type'],
    client['fonts_hash'],
    present(client['webgl_renderer'])
        ? client['webgl_renderer']
        : client['webgl_params_hash'],
  ].where(present).length;
  if (firefox || !hasChromiumHints) {
    return 'low';
  }
  if (signals < 3) {
    return 'medium';
  }
  return 'high';
}

String _solvePow(String nonce, int difficulty, [int maxIterations = 200000]) {
  const int mask32 = 0xFFFFFFFF;
  const int bufferSize = 512;
  const int bufferMask = 511;
  const int initConst = 2654435761;
  const int finalConst = 2246822519;
  int rotl(int value, int shift) =>
      ((value << shift) | (value >> (32 - shift))) & mask32;
  final List<int> prefix = latin1.encode('$nonce:');
  final List<int> buf = List<int>.filled(bufferSize, 0);
  for (int counter = 0; counter <= maxIterations; counter++) {
    final List<int> input = [...prefix, ...latin1.encode(counter.toString())];
    int s0 = 1779033703;
    int s1 = 3144134277;
    int s2 = 1013904242;
    int s3 = 2773480762;
    for (final int byte in input) {
      s0 = (s0 + (byte & 0xFF)) & mask32;
      s0 = rotl(s0, 7);
      s0 = (s0 + s1) & mask32;
      s3 = rotl(s3 ^ s0, 16);
      s2 = (s2 + s3) & mask32;
      s1 = rotl(s1 ^ s2, 12);
      s0 = (s0 + s1) & mask32;
      s3 = rotl(s3 ^ s0, 8);
      s2 = (s2 + s3) & mask32;
      s1 = rotl(s1 ^ s2, 7);
    }
    for (int i = 0; i < 8; i++) {
      s0 = (s0 + s1) & mask32;
      s3 = rotl(s3 ^ s0, 16);
      s2 = (s2 + s3) & mask32;
      s1 = rotl(s1 ^ s2, 12);
      s0 = (s0 + s1) & mask32;
      s3 = rotl(s3 ^ s0, 8);
      s2 = (s2 + s3) & mask32;
      s1 = rotl(s1 ^ s2, 7);
    }
    for (int i = 0; i < bufferSize; i++) {
      s0 = (s0 + s1) & mask32;
      s3 = rotl(s3 ^ s0, 16);
      s2 = (s2 + s3) & mask32;
      s1 = rotl(s1 ^ s2, 12);
      s0 = (s0 + s1) & mask32;
      s3 = rotl(s3 ^ s0, 8);
      s2 = (s2 + s3) & mask32;
      s1 = rotl(s1 ^ s2, 7);
      buf[i] = (s0 ^ s2) & mask32;
    }
    for (int round = 0; round < 2; round++) {
      for (int si = 0; si < bufferSize; si++) {
        final int a = buf[si] & bufferMask;
        int c = (buf[si] + buf[a]) & mask32;
        c = rotl(c, 13);
        c = (c ^ ((buf[(si + 1) & bufferMask] * initConst) & mask32)) & mask32;
        buf[si] = c;
        s0 = (s0 ^ c) & mask32;
        s0 = (s0 + s1) & mask32;
        s3 = rotl(s3 ^ s0, 16);
        s2 = (s2 + s3) & mask32;
        s1 = rotl(s1 ^ s2, 12);
        s0 = (s0 + s1) & mask32;
        s3 = rotl(s3 ^ s0, 8);
        s2 = (s2 + s3) & mask32;
        s1 = rotl(s1 ^ s2, 7);
      }
    }
    s0 = (s0 + s1) & mask32;
    s3 = rotl(s3 ^ s0, 16);
    s2 = (s2 + s3) & mask32;
    s1 = rotl(s1 ^ s2, 12);
    s0 = (s0 + s1) & mask32;
    s3 = rotl(s3 ^ s0, 8);
    s2 = (s2 + s3) & mask32;
    s1 = rotl(s1 ^ s2, 7);
    int outVal = s0;
    for (int ci = 0; ci < 64; ci++) {
      final int d = buf[ci];
      outVal = (outVal + d) & mask32;
      outVal = rotl(outVal, 5);
      outVal = (outVal ^ ((d * finalConst) & mask32)) & mask32;
    }
    outVal = (outVal ^ s2) & mask32;
    final int leading = outVal == 0 ? 32 : 32 - outVal.bitLength;
    if (leading >= difficulty) {
      return counter.toString();
    }
  }
  throw StateError('PoW solver: no solution found');
}
