class VerificationReport {
  final bool canOpen;
  final bool pageCountMatch;
  final int expectedPages;
  final int actualPages;

  final bool redactedAreasAreSolidBlack;
  final int totalAreasVerified;

  final bool noTextLayer;

  final bool noHiddenAttachments;

  final String sha256Digest;
  final String finalPdfPath;
  final int fileSize;

  final String? failureMessage;

  final bool keepsText;
  final List<int> rasterizedPageNumbers;
  final String? modeNote;

  const VerificationReport({
    required this.canOpen,
    required this.pageCountMatch,
    required this.expectedPages,
    required this.actualPages,
    required this.redactedAreasAreSolidBlack,
    required this.totalAreasVerified,
    required this.noTextLayer,
    required this.noHiddenAttachments,
    required this.sha256Digest,
    required this.finalPdfPath,
    required this.fileSize,
    this.failureMessage,
    this.keepsText = false,
    this.rasterizedPageNumbers = const [],
    this.modeNote,
  });

  VerificationReport withPath(String newPath) => VerificationReport(
    canOpen: canOpen,
    pageCountMatch: pageCountMatch,
    expectedPages: expectedPages,
    actualPages: actualPages,
    redactedAreasAreSolidBlack: redactedAreasAreSolidBlack,
    totalAreasVerified: totalAreasVerified,
    noTextLayer: noTextLayer,
    noHiddenAttachments: noHiddenAttachments,
    sha256Digest: sha256Digest,
    finalPdfPath: newPath,
    fileSize: fileSize,
    failureMessage: failureMessage,
    keepsText: keepsText,
    rasterizedPageNumbers: rasterizedPageNumbers,
    modeNote: modeNote,
  );

  VerificationReport withModeNote(String note) => VerificationReport(
    canOpen: canOpen,
    pageCountMatch: pageCountMatch,
    expectedPages: expectedPages,
    actualPages: actualPages,
    redactedAreasAreSolidBlack: redactedAreasAreSolidBlack,
    totalAreasVerified: totalAreasVerified,
    noTextLayer: noTextLayer,
    noHiddenAttachments: noHiddenAttachments,
    sha256Digest: sha256Digest,
    finalPdfPath: finalPdfPath,
    fileSize: fileSize,
    failureMessage: failureMessage,
    keepsText: keepsText,
    rasterizedPageNumbers: rasterizedPageNumbers,
    modeNote: note,
  );

  bool get isPassed =>
      canOpen &&
      pageCountMatch &&
      redactedAreasAreSolidBlack &&
      noTextLayer &&
      noHiddenAttachments &&
      failureMessage == null;
}
