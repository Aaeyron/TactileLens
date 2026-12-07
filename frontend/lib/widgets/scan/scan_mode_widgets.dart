// GUIDE: Small widgets and dialogs about online/offline scan mode.
// TAGALOG: Maliliit na widget at dialog tungkol sa online/offline mode.

import 'package:flutter/material.dart';

import '../../models/ai/scan_document_result.dart';
import '../../models/ai/scan_processing_mode.dart';
import '../../services/ai/ai_service.dart';
import '../../styles/screens/scan/scan_screen_styles.dart';

/// Signed-in teachers scan online only and guests on this phone only; there
/// is no choice and no switching between the two.
abstract final class ScanModeText {
  static const String guestHint =
      'Guest scans are always processed on this phone.';

  static const String privacyTitle = 'Online scanning';

  static const String privacyMessage =
      'Online scans are processed by a third-party service.';

  static const String continueOnline = 'Continue online';

  static const String processedOnline = 'Processed online (PaddleOCR-VL).';

  static const String processedOnDevice = 'Processed on this device.';

  static const String processedNoConnection =
      'No connection: scanned on-device.';

  // The read-only mode label on the scan sheet.
  static const String modeOnline = 'Scanning online';
  static const String modeOnDevice = 'Scanning on this device';

  static const String modeOnlineDetail =
      'Signed in. Online scanning needs an internet connection.';

  static const String modeOnlineSemantics =
      'Scan mode: online, because you are signed in. Online scanning needs '
      'an internet connection.';

  static const String modeGuestSemantics =
      'Scan mode: on this device. Guest scans are always processed on this '
      'phone.';

  static const String processedOnDeviceAfterOnline =
      'Processed on this device, because the online scan did not finish.';

  static const String onlineFailedTitle = 'Online scan did not finish';
  static const String scanLimitTitle = 'Online scan limit reached';
  static const String hostedQuotaTitle = 'Online scanning is unavailable today';

  static const String tryAgainLater =
      'Check your internet connection and try again.';

  static const String ok = 'OK';
  static const String notNow = 'Not now';

  static const String scanInProgress =
      'A scan is already running for your account. Wait for it to finish, '
      'then try again.';
}

// Text like "Read online" or "Read on this phone" (Label kung saan binasa)
/// Which mode produced [result], shown on every result. The two fallback
/// labels only appear with AIService's `hybrid` build mode; the Scan screen
/// uses `session`, where a signed-in scan never falls back to the device.
String processedByLabel(ScanDocumentResult result) {
  if (result.processingMode == ScanProcessingMode.online) {
    return ScanModeText.processedOnline;
  }

  if (result.noConnection) {
    return ScanModeText.processedNoConnection;
  }

  return result.fellBackFromOnline
      ? ScanModeText.processedOnDeviceAfterOnline
      : ScanModeText.processedOnDevice;
}

/// Title and message shown after an online scan failed with [error].
({String title, String message}) onlineFailureText(AIServiceException error) {
  final String title = error.isScanLimit
      ? ScanModeText.scanLimitTitle
      : error.code == 'hosted_ocr_quota'
      ? ScanModeText.hostedQuotaTitle
      : ScanModeText.onlineFailedTitle;

  final Duration? wait = error.retryAfter;
  final String after = error.isScanLimit && wait != null
      ? 'Online scanning is available again in about ${_minutes(wait)}.'
      : error.isScanLimit || error.code == 'hosted_ocr_quota'
      ? ''
      : ScanModeText.tryAgainLater;

  return (
    title: title,
    message: after.isEmpty ? error.message : '${error.message} $after',
  );
}

String _minutes(Duration wait) {
  final int minutes = (wait.inSeconds / 60).ceil();
  return minutes == 1 ? '1 minute' : '$minutes minutes';
}

// Dialog when the online scan fails (Dialog kapag pumalya ang online)
/// Says why an online scan failed. The page is never scanned on the device
/// instead: signed-in teachers scan online only.
Future<void> showOnlineFailedDialog(
  BuildContext context,
  AIServiceException error,
) {
  final ({String title, String message}) text = onlineFailureText(error);

  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        backgroundColor: ScanScreenStyles.dialogBackgroundColor,
        icon: const Icon(
          ScanScreenStyles.onlineFailedIcon,
          color: ScanScreenStyles.primaryColor,
        ),
        title: Text(text.title, style: ScanScreenStyles.dialogTitleStyle),
        content: Text(text.message, style: ScanScreenStyles.dialogBodyStyle),
        actions: <Widget>[
          FilledButton(
            style: ScanScreenStyles.dialogPrimaryButtonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(ScanModeText.ok),
          ),
        ],
      );
    },
  );
}

// Shows the current mode (Ipinapakita ang mode)
/// Where this scan will be processed, read-only: online when signed in, on
/// the device for guests. One label for screen readers.
class ScanModeLabel extends StatelessWidget {
  const ScanModeLabel({super.key, required this.isGuest});

  final bool isGuest;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: isGuest
          ? ScanModeText.modeGuestSemantics
          : ScanModeText.modeOnlineSemantics,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  isGuest
                      ? ScanScreenStyles.onDeviceModeIcon
                      : ScanScreenStyles.onlineModeIcon,
                  size: ScanScreenStyles.scanModeLabelIconSize,
                  color: ScanScreenStyles.primaryColor,
                ),
                const SizedBox(width: ScanScreenStyles.scanModeLabelIconGap),
                // Wraps at large text sizes instead of running off a small
                // screen.
                Flexible(
                  child: Text(
                    isGuest
                        ? ScanModeText.modeOnDevice
                        : ScanModeText.modeOnline,
                    style: ScanScreenStyles.scanModeLabelStyle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: ScanScreenStyles.scanModeSpacing),
            Text(
              isGuest ? ScanModeText.guestHint : ScanModeText.modeOnlineDetail,
              textAlign: TextAlign.center,
              style: ScanScreenStyles.scanModeHintStyle,
            ),
          ],
        ),
      ),
    );
  }
}

// Privacy notice before the first online scan (Paalala bago ang unang online scan)
/// Shown before the first online scan. True only if the teacher chose
/// Continue online; Not now, or closing it, cancels this scan.
Future<bool> showOnlinePrivacyNotice(BuildContext context) async {
  final bool? accepted = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        backgroundColor: ScanScreenStyles.dialogBackgroundColor,
        icon: const Icon(
          ScanScreenStyles.privacyNoticeIcon,
          color: ScanScreenStyles.primaryColor,
        ),
        title: const Text(
          ScanModeText.privacyTitle,
          style: ScanScreenStyles.dialogTitleStyle,
        ),
        content: const Text(
          ScanModeText.privacyMessage,
          style: ScanScreenStyles.dialogBodyStyle,
        ),
        actions: <Widget>[
          TextButton(
            style: ScanScreenStyles.dialogSecondaryButtonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(ScanModeText.notNow),
          ),
          FilledButton(
            style: ScanScreenStyles.dialogPrimaryButtonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(ScanModeText.continueOnline),
          ),
        ],
      );
    },
  );

  return accepted ?? false;
}

// Message when offline models are missing (Mensahe kapag walang offline model)
/// Shown under the Scan header when an on-device model is missing or
/// damaged: what is wrong and what to do, instead of a failed scan later.
/// Screen readers announce it when it appears.
class OnDeviceModelProblem extends StatelessWidget {
  const OnDeviceModelProblem({
    super.key,
    required this.title,
    required this.problems,
  });

  final String title;

  /// Messages from the model check, written for a teacher.
  final List<String> problems;

  @override
  Widget build(BuildContext context) {
    // Several damaged models share one remedy; show each message once.
    final List<String> messages = problems.toSet().toList(growable: false);

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        color: ScanScreenStyles.modelProblemBackgroundColor,
        padding: ScanScreenStyles.modelProblemPadding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Icon(
              ScanScreenStyles.modelProblemIcon,
              color: ScanScreenStyles.modelProblemTextColor,
            ),
            const SizedBox(width: ScanScreenStyles.modelProblemIconSpacing),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: ScanScreenStyles.modelProblemTitleStyle),
                  for (final String message in messages)
                    Text(
                      message,
                      style: ScanScreenStyles.modelProblemTextStyle,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
