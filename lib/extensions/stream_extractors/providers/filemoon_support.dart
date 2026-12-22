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

Map<String, Object?> _clientFingerprint(String userAgent) {
  String randomHash() {
    final Random random = Random.secure();
    final List<int> bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return _base64Url(bytes);
  }

  return {
    'user_agent': userAgent,
    'pixel_ratio': 1,
    'screen_width': 1920,
    'screen_height': 1080,
    'color_depth': 24,
    'languages': ['en-US', 'en'],
    'timezone': 'America/New_York',
    'hardware_concurrency': 8,
    'touch_points': 0,
    'webgl_vendor': 'Google Inc. (Intel)',
    'webgl_renderer': 'ANGLE (Intel, Intel(R) UHD Graphics 630, OpenGL 4.5)',
    'canvas_hash': randomHash(),
    'audio_hash': randomHash(),
    'webgl_params_hash': randomHash(),
    'fonts_hash': randomHash(),
    'codecs_hash': randomHash(),
    'media_devices': 'ai0ao0vi0',
    'pointer_type': 'fine,hover',
    'extra': {'vendor': '', 'appVersion': '5.0 (X11)'},
  };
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
