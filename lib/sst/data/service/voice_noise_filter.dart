/// Filters pauses, filler words, and non-sense talk from voice transcripts
/// before the parser runs.
///
/// Techniques:
///   * Hamza/tanween normalization: أإآء → ا, tashkeel removal — so "آه" and
///     "اه" match the same filler entry, and tanween is stripped.
///   * Repetitive characters (regex): removes "ااااا", "ههههه", "mmmm"
///   * Repetitive words (regex): removes "بنزين بنزين بنزين"
///   * Short non-Arabic token filter: drops isolated noise characters (< 2 chars)
///   * Filler word list: exact match removal of common Egyptian Arabic fillers
///   * Non-speech labels: strips [breathing], [street noise], [laughter], etc.
///   * ASR placeholder filter: strips "$1", "$2", etc. left by the ASR.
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
    'اه', // "ah" — hesitation sound (no madda variant)
    'اخ',
    'اههههه',
    'اااهههه',
    'همم',
    'ممممم',
    'هههممم',
    'هم',
    'اغا',
    'احا',
    'ا', // standalone alif — leftover after repetitive-char collapse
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

  /// ASR placeholder patterns: Moonshine outputs "$1", "$2", etc. for unclear
  /// audio segments.
  static final _asrPlaceholder = RegExp(r'\$\d+');

  /// Non-speech labels bracketed in transcripts.
  static final _nonSpeechLabel = RegExp(r'\[[^\]]*\]', caseSensitive: false);

  /// Repetitive characters (4+ same char): "ااااا", "ههههه", "mmmm".
  static final _repetitiveChars = RegExp(r'(.)\1{3,}');

  /// Repetitive words: "بنزين بنزين بنزين".
  static final _repetitiveWords = RegExp(r'(\S+)\s+\1\s*\1');

  /// Punctuation marks to strip: Arabic and English periods, commas,
  /// semicolons, exclamation, question marks.
  static final _punctuation = RegExp(r'[.,;!؟،،]');

  /// Short isolated non-Arabic token (< 2 chars, non-Arabic script).
  static final _shortNonArabic = RegExp(r'^[^\u0600-\u065F\u0660-\u06FF]{1}$');

  /// Arabic character variants (إأآٱ → ا, ى → ي, ة → ه, ؤ → و, ئ → ي).
  static final _hamzaVariants = RegExp('[إأآٱ]');

  /// Arabic diacritics (tashkeel including tanween) and tatweel.
  static final _diacritics = RegExp(r'[\u064b-\u065f\u0670\u0640]');

  /// Cleans [raw] transcript: normalizes hamza/tanween, removes non-speech
  /// labels, repetitive chars/words, filler words, ASR placeholders, and
  /// short noise tokens.
  String filter(String raw) {
    if (raw.isEmpty) return raw;

    var text = raw;

    // 0. Normalize hamza/tanween so variant spellings match filler words.
    text = text
        .replaceAll(_hamzaVariants, 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي')
        .replaceAll(_diacritics, '');

    // EDGE CASE *HARDCODED* BECAUSE OF A MISHEARING AND MISTRANCSCRIPTING
    text = text.replaceAll('ابطت', 'قبضت');
    text = text.replaceAll('ابط', 'قبضت');

    // 1. Strip non-speech labels like [breathing], [street noise].
    text = text.replaceAll(_nonSpeechLabel, ' ');

    // 2. Strip ASR placeholders like "$1", "$2" (early pass).
    text = text.replaceAll(_asrPlaceholder, ' ');

    // 3. Collapse repetitive characters: "ااااا" -> "ا", "ههههه" -> "ه".
    text = text.replaceAll(_repetitiveChars, r'$1');

    // 4. Collapse repetitive words: "بنزين بنزين بنزين" -> "بنزين".
    text = text.replaceAll(_repetitiveWords, r'$1 ');

    // 5. Strip punctuation: "أكل و...." -> "أكل و".
    text = text.replaceAll(_punctuation, ' ');

    // 6. Strip اه.
    text = text.replaceAll('اه', '');

    // 7. Strip double spcaes.
    text = text.replaceAll(RegExp(r'\s{2,}'), ' ').trim();

    // 8. Strip all repetitive characters.
    text = text.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m.group(1)!);

    // 9. Remove filler words (whole-word match).
    for (final filler in _fillerWords) {
      text = text.replaceAll(
        RegExp(r'\b' + RegExp.escape(filler) + r'\b', caseSensitive: false),
        ' ',
      );
    }

    // 10. Remove short isolated non-Arabic noise tokens.
    text = text
        .split(RegExp(r'\s+'))
        .where((token) {
          if (token.isEmpty) return false;
          if (_shortNonArabic.hasMatch(token)) return false;
          return true;
        })
        .join(' ');

    // 11. Final safety net: strip any ASR placeholders that survived.
    text = text.replaceAll(_asrPlaceholder, ' ');

    // 12. Final whitespace collapse: remove any multiple spaces introduced by
    // placeholder stripping or filler word removal above.
    text = text.replaceAll(RegExp(r'\s{2,}'), ' ').trim();

    return text.trim();
  }
}
