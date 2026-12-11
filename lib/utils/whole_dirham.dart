/// Whole dirhams. 0.50 and above rounds up (12.91 → 13, 12.49 → 12).
int wholeDirham(num value) {
  if (value.isNaN || value.isInfinite) return 0;
  return value.round();
}

extension WholeDirhamText on num {
  String get mad => wholeDirham(this).toString();
}
