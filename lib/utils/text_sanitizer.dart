class TextSanitizer {
  TextSanitizer._();

  static final RegExp _unsupportedEmojiRegex = RegExp(
    r'[\u{1F1E6}-\u{1F1FF}\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]',
    unicode: true,
  );

  static String stripUnsupportedEmoji(String value) {
    return value.replaceAll(_unsupportedEmojiRegex, '').trim();
  }
}
