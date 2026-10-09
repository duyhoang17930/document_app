String sanitizeFileName(String input, {String fallback = 'untitled'}) {
  var value = input.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  value = value.replaceAll(RegExp(r'\s+'), ' ');
  value = value.replaceAll(RegExp(r'^[._]+'), '');
  if (value.isEmpty || value == '.' || value == '..') return fallback;
  return value;
}
