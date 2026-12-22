import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:path_provider/path_provider.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:share_plus/share_plus.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/util/deep_link_helper.dart';
import 'package:kinos/util/localization_helper.dart';

Future<void> openAuthLinkDialog(
  BuildContext context, {
  required String serverUrl,
  String? seerrUrl,
  required AccountModel user,
}) {
  return showKinosWindow(context,builder: (context) => AuthLinkDialog(
      serverUrl: serverUrl,
      seerrUrl: seerrUrl,
      user: user,
    ),
  );
}

class AuthLinkDialog extends StatefulWidget {
  final String serverUrl;
  final String? seerrUrl;
  final AccountModel user;

  const AuthLinkDialog({
    required this.serverUrl,
    this.seerrUrl,
    required this.user,
    super.key,
  });

  @override
  State<AuthLinkDialog> createState() => _AuthLinkDialogState();
}

class _AuthLinkDialogState extends State<AuthLinkDialog> {
  late final serverTextController = TextEditingController(text: widget.serverUrl);
  late final seerrTextController = TextEditingController(text: widget.seerrUrl);
  late final usernameController = TextEditingController(text: widget.user.name);
  late final passwordController = TextEditingController();

  AuthLinkData linkData = AuthLinkData(
    serverUrl: '',
    userName: '',
  );

  String linkUrl = '';

  @override
  void initState() {
    super.initState();
    _updateLink();
  }

  @override
  void dispose() {
    serverTextController.dispose();
    seerrTextController.dispose();
    usernameController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  late final qrDecoration = PrettyQrDecoration(
    image: PrettyQrDecorationImage(
      image: Image.asset("icons/kinos_notification_icon.png").image,
      colorFilter: ColorFilter.mode(
        Theme.of(context).colorScheme.primary,
        BlendMode.srcIn,
      ),
      scale: 0.25,
      isAntiAlias: true,
      padding: const EdgeInsets.all(8),
      clipper: const PrettyQrCircleClipper(),
    ),
    quietZone: const PrettyQrPixelsQuietZone(24),
    background: Theme.of(context).colorScheme.surfaceContainer,
    // This pinned dependency exposes custom finder patterns as experimental.
    // ignore: experimental_member_use
    shape: PrettyQrShape.custom(
      PrettyQrSmoothSymbol(
        roundFactor: 1,
        color: Theme.of(context).colorScheme.primary,
      ),
      finderPattern: PrettyQrSmoothSymbol(
        color: Theme.of(context).colorScheme.primary,
      ),
      alignmentPatterns: PrettyQrSmoothSymbol(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return KinosWindow(
      title: context.localized.generateLoginLink(widget.user.name),
      width: AppWindow.wideWidth,
      scrolls: true,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.close),
        ),
        OutlinedButton(
          onPressed: _shareQr,
          child: Text(context.localized.shareQRCode),
        ),
        FilledButton(
          onPressed: () => SharePlus.instance.share(ShareParams(text: linkUrl)),
          child: Text(context.localized.shareLoginLink),
        ),
      ],
      child: Wrap(
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.md,
        children: [
          SizedBox(
            width: 275,
            child: Column(
              spacing: AppSpacing.xs,
              children: [
                Container(
                        width: 275,
                        height: 275,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        clipBehavior: Clip.hardEdge,
                        child: PrettyQrView(
                          qrImage: QrImage(
                            QrCode.fromData(data: linkUrl, errorCorrectLevel: QrErrorCorrectLevel.M),
                          ),
                          decoration: qrDecoration,
                        ),
                      ),
                KinosCheckRow(
                  label: linkUrl,
                  value: false,
                  mark: const Icon(Icons.copy_rounded),
                  onTap: _copyLink,
                ),
              ],
            ),
          ),
          SizedBox(
            width: 420,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.xs,
              children: [
                OutlinedTextField(
                        controller: serverTextController,
                        label: context.localized.server,
                        onChanged: (_) => setState(_updateLink),
                      ),OutlinedTextField(
                        controller: seerrTextController,
                        label: context.localized.seerr,
                        onChanged: (_) => setState(_updateLink),
                      ),OutlinedTextField(
                        controller: usernameController,
                        label: context.localized.username,
                        onChanged: (_) => setState(_updateLink),
                      ),OutlinedTextField(
                        controller: passwordController,
                        label: context.localized.password,
                        keyboardType: TextInputType.visiblePassword,
                        autocorrect: false,
                        subLabel: context.localized.passwordNotRequired,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(_updateLink),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _updateLink() {
    linkData = AuthLinkData(
      serverUrl: serverTextController.text,
      seerrUrl: seerrTextController.text.isEmpty ? null : seerrTextController.text,
      userName: usernameController.text,
      password: passwordController.text.isEmpty ? null : passwordController.text,
    );
    linkUrl = buildAuthUrl(linkData);
  }

  Future<void> _shareQr() async {
    final qrCode = QrCode.fromData(
      data: linkUrl,
      errorCorrectLevel: QrErrorCorrectLevel.H,
    );
    final qrImage = QrImage(qrCode);
    final qrImageBytes = await qrImage.toImageAsBytes(
      size: 512,
      format: ui.ImageByteFormat.png,
      decoration: qrDecoration,
    );
    if (qrImageBytes == null) {
      if (context.mounted) {
        KinosSnack.show(
          context.localized.invalidAuthLink,
        );
      }
      return;
    }
    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/auth_qr.png');
    await file.writeAsBytes(qrImageBytes.buffer.asUint8List());
    await SharePlus.instance.share(
      ShareParams(
        title: context.localized.generateLoginLink(widget.user.name),
        uri: Uri.parse(linkUrl),
        fileNameOverrides: [context.localized.generateLoginLink(widget.user.name)],
        files: [XFile(file.path, bytes: qrImageBytes.buffer.asUint8List())],
        previewThumbnail: XFile(file.path, bytes: qrImageBytes.buffer.asUint8List()),
      ),
    );
    await file.delete();
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: linkUrl));
    if (context.mounted) {
      KinosSnack.show(
        context.localized.copiedToClipboard,
      );
    }
  }
}
