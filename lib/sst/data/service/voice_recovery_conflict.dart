class VoiceRecoveryConflict implements Exception {
  const VoiceRecoveryConflict(this.code, {this.temporary = false});

  final String code;
  final bool temporary;
}
