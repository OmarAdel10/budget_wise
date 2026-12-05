/// Filters pauses, filler words, and non-sense talk from voice transcripts
/// before the parser runs.
///
/// Techniques:
///   * Repetitive characters (regex): removes "ااااا", "ههههه", "mmmm"
///   * Repetitive words (regex): removes "بنزين بنزين بنزين"
///   * Short non-Arabic token filter: drops isolated noise characters (< 2 chars)
///   * Filler word list: exact match removal of common Egyptian Arabic fillers
///   * Non-speech labels: strips [breathing], [street noise], [laughter], etc.
///
/// Filler word sources: research on Egyptian Arabic speech disfluencies
/// (Talkpal, Cleo Lingo, Varsity Tutors, YouTube Egyptian Arabic lessons).
/// Words with transactional meaning (e.g. "و" conjunction, "ده/دي" demonstrative)
/// are deliberately excluded so the parser can still use them.
class VoiceNoiseFilter {
  static const _fillerWords = <String>{
    // Arabic fillers / disfluencies (Egyptian dialect) — researched via Tavily
    // talkpal.ai, cleolingo.com, varsitytutors.com, YouTube Egyptian lessons.
    'يعني', // "I mean / like / ummm" — most common Egyptian filler
    'طيب', // "okay / well / alright" — transition filler
    'اممم', // "um" — hesitation sound
    'ممم', // "mmm" — hesitation sound
    'والله', // "by God" — emphasis filler
    'خلاص', // "enough / finished / okay" — end-of-topic filler
    'آها', // "uh-huh" — back-channel
    'آه', // "ah" — hesitation sound
    'أصلا', // "originally / seriously" — emphasis filler
    'كده', // "like that / so" — generalization filler
    // Repetitive character strings (laughter, pauses, nonsense):
    // 'ههههههههه', 'ااااااااااااا', and any similar 4+ repeated char are
    // also caught by _repetitiveChars regex below.
    'ههههههههه',
    'ااااااااااااا',
    // English fillers commonly mixed into Arabic speech
    'uh', 'um', 'hmm', 'like', 'you know', 'basically', 'actually',
  };

  /// Non-speech labels bracketed in transcripts.
  static final _nonSpeechLabel = RegExp(r'\[[^\]]*\]', caseSensitive: false);

  /// Repetitive characters (4+ same char): "ااااا", "ههههه", "mmmm".
  static final _repetitiveChars = RegExp(r'(.)\1{3,}');

  /// Repetitive words: "بنزين بنزين بنزين".
  static final _repetitiveWords = RegExp(r'(\S+)\s+\1\s*\1');

  /// Short isolated non-Arabic token (< 2 chars, non-Arabic script).
  static final _shortNonArabic = RegExp(r'^[^\u0600-\u065F\u0660-\u06FF]{1}$');

  /// Cleans [raw] transcript: removes non-speech labels, repetitive chars/words,
  /// filler words, and short noise tokens.
  String filter(String raw) {
    if (raw.isEmpty) return raw;

    var text = raw;

    // 1. Strip non-speech labels like [breathing], [street noise].
    text = text.replaceAll(_nonSpeechLabel, ' ');

    // 2. Collapse repetitive characters: "ااااا" -> "ا", "ههههه" -> "ه".
    text = text.replaceAll(_repetitiveChars, r'$1');

    // 3. Collapse repetitive words: "بنزين بنزين بنزين" -> "بنزين".
    text = text.replaceAll(_repetitiveWords, r'$1 ');

    // 4. Remove filler words (whole-word match).
    for (final filler in _fillerWords) {
      text = text.replaceAll(
        RegExp(r'\b' + RegExp.escape(filler) + r'\b', caseSensitive: false),
        ' ',
      );
    }

    // 5. Remove short isolated non-Arabic noise tokens.
    text = text
        .split(RegExp(r'\s+'))
        .where((token) {
          if (token.isEmpty) return false;
          if (_shortNonArabic.hasMatch(token)) return false;
          return true;
        })
        .join(' ');

    return text.trim();
  }
}
