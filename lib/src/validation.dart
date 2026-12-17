import 'dart:convert';

import 'sync_error.dart';
import 'sync_limits.dart';

final RegExp _operationIdPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]*$');
final RegExp _operationTypePattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:/-]*$');
final RegExp _errorCodePattern = RegExp(r'^[a-z0-9-]{1,64}$');

/// Validates an operation identifier used in memory and in file names.
void validateOperationId(String id) {
  if (id.isEmpty || id.length > maxOperationIdLength || !_operationIdPattern.hasMatch(id)) {
    throw InvalidOperationError('operation id must be 1 to $maxOperationIdLength ASCII letters, digits, "-" or "_"');
  }
}

/// Validates an operation type.
void validateOperationType(String operationType) {
  if (operationType.isEmpty ||
      operationType.length > maxOperationTypeLength ||
      !_operationTypePattern.hasMatch(operationType)) {
    throw InvalidOperationError(
      'operation type must be 1 to $maxOperationTypeLength ASCII letters, digits or "._: /-"',
    );
  }
}

/// Validates a retry-attempt counter.
void validateAttempts(int attempts) {
  if (attempts < 0 || attempts > maxRetryAttempts) {
    throw InvalidOperationError('attempts must be between 0 and $maxRetryAttempts');
  }
}

/// Validates a stored error code, allowing null.
void validateErrorCode(String? errorCode) {
  if (errorCode != null && !isValidErrorCode(errorCode)) {
    throw InvalidOperationError('error code must be 1 to 64 lower-case ASCII letters, digits or "-"');
  }
}

/// Returns whether [code] is a safe machine-readable error code.
bool isValidErrorCode(String code) => _errorCodePattern.hasMatch(code);

/// Validates and deep-copies a JSON object, enforcing size and depth limits.
Map<String, Object?> normalizeJsonMap(Object? value, {String field = 'payload'}) {
  if (value is! Map<Object?, Object?>) {
    throw InvalidOperationError('$field must be a JSON object');
  }
  final normalized = _normalizeMap(value, field, 0, Set<Object>.identity());
  final String encoded;
  try {
    encoded = jsonEncode(normalized);
  } on JsonUnsupportedObjectError {
    throw InvalidOperationError('$field contains a value that is not JSON encodable');
  }
  if (utf8.encode(encoded).length > maxOperationPayloadBytes) {
    throw PayloadTooLargeError('$field exceeds the maximum size of $maxOperationPayloadBytes bytes');
  }
  return normalized;
}

Map<String, Object?> _normalizeMap(Map<Object?, Object?> source, String field, int depth, Set<Object> seen) {
  if (depth > maxJsonDepth) {
    throw InvalidOperationError('$field exceeds the maximum JSON depth');
  }
  if (!seen.add(source)) {
    throw InvalidOperationError('$field must not contain cycles');
  }
  final keys = <String>[];
  for (final key in source.keys) {
    if (key is! String) {
      throw InvalidOperationError('$field contains a non-string key');
    }
    if (key.length > maxJsonStringLength) {
      throw InvalidOperationError('$field contains a key that is too long');
    }
    keys.add(key);
  }
  keys.sort();
  final result = <String, Object?>{};
  for (final key in keys) {
    result[key] = _normalizeValue(source[key], field, depth + 1, seen);
  }
  seen.remove(source);
  return Map<String, Object?>.unmodifiable(result);
}

Object? _normalizeValue(Object? value, String field, int depth, Set<Object> seen) {
  if (depth > maxJsonDepth) {
    throw InvalidOperationError('$field exceeds the maximum JSON depth');
  }
  if (value == null || value is bool) {
    return value;
  }
  if (value is String) {
    if (value.length > maxJsonStringLength) {
      throw InvalidOperationError('$field contains a string that is too long');
    }
    return value;
  }
  if (value is num) {
    if (!value.isFinite) {
      throw InvalidOperationError('$field contains a non-finite number');
    }
    return value;
  }
  if (value is List<Object?>) {
    if (!seen.add(value)) {
      throw InvalidOperationError('$field must not contain cycles');
    }
    final result = <Object?>[for (final item in value) _normalizeValue(item, field, depth + 1, seen)];
    seen.remove(value);
    return List<Object?>.unmodifiable(result);
  }
  if (value is Map<Object?, Object?>) {
    return _normalizeMap(value, field, depth + 1, seen);
  }
  throw InvalidOperationError('$field contains an unsupported value');
}

/// Rejects JSON text that is unbalanced or deeper than [maxDepth].
void checkJsonTextDepth(String text, {int maxDepth = maxJsonDepth + 8}) {
  var depth = 0;
  var inString = false;
  var escaped = false;
  for (final code in text.codeUnits) {
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (code == 0x5C) {
        escaped = true;
      } else if (code == 0x22) {
        inString = false;
      }
      continue;
    }
    if (code == 0x22) {
      inString = true;
      continue;
    }
    if (code == 0x7B || code == 0x5B) {
      depth++;
      if (depth > maxDepth) {
        throw InvalidOperationError('serialized data exceeds the maximum JSON depth');
      }
    } else if (code == 0x7D || code == 0x5D) {
      depth--;
      if (depth < 0) {
        throw InvalidOperationError('serialized data has unbalanced JSON brackets');
      }
    }
  }
  if (inString || depth != 0) {
    throw InvalidOperationError('serialized data has unbalanced JSON syntax');
  }
}
