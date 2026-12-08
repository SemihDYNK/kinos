import 'package:desktop_drop/desktop_drop.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:flutter/foundation.dart';
// ignore: depend_on_referenced_packages
import 'package:path/path.dart' as p;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class KinosFile {
  final String name;
  final String? path;
  final Uint8List? data;
  KinosFile({
    required this.name,
    this.path,
    this.data,
  });

  static final Set<String> imageTypes = {
    "png",
    "jpg",
    "jpeg",
    "webp",
    "gif",
  };

  @override
  String toString() => 'KinosFile(name: $name, path: $path, data: ${data?.length})';
}

class FilePickerBar extends ConsumerStatefulWidget {
  final Function(List<KinosFile> file)? onFilesPicked;
  final Function(String url)? urlPicked;
  final Set<String> extensions;
  final bool multipleFiles;
  const FilePickerBar({
    this.onFilesPicked,
    this.urlPicked,
    this.multipleFiles = false,
    this.extensions = const {},
    super.key,
  });

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _FilePickerBarState();
}

class _FilePickerBarState extends ConsumerState<FilePickerBar> {
  final TextEditingController controller = TextEditingController();
  bool dragStart = false;
  bool inputField = false;

  @override
  Widget build(BuildContext context) {
    return DropTarget(
      enable: !inputField,
      onDragEntered: (details) => setState(() => dragStart = true),
      onDragDone: (details) async {
        if (widget.multipleFiles) {
          List<KinosFile> newFiles = [];
          await Future.forEach(details.files, (element) async {
            if (widget.extensions.contains(p.extension(element.path).substring(1))) {
              newFiles.add(
                KinosFile(
                  name: element.name,
                  path: element.path,
                  data: await element.readAsBytes(),
                ),
              );
            }
          });
          widget.onFilesPicked?.call(newFiles);
        } else {
          final file = details.files.lastOrNull;
          if (file != null) {
            widget.onFilesPicked?.call([
              KinosFile(
                name: file.name,
                path: file.path,
                data: await file.readAsBytes(),
              )
            ]);
          }
        }
      },
      onDragExited: (details) => setState(() => dragStart = false),
      child: Container(
        constraints: const BoxConstraints(minHeight: 50, minWidth: 50),
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        decoration: BoxDecoration(
          color: dragStart ? AppMaterial.activeFill : AppMaterial.idleFill,
          borderRadius: AppRadii.controlBorder,
          border: Border.all(color: dragStart ? AppColors.focus : AppMaterial.idleEdge),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: inputField
              ? OutlinedTextField(
                  controller: controller,
                  autoFocus: true,
                  onSubmitted: (value) {
                    if (_parseUrl(value)) {
                      widget.urlPicked?.call(value);
                    }
                    controller.text = "";
                    setState(() => inputField = false);
                  },
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (AdaptiveLayout.of(context).isDesktop || kIsWeb)
                      Row(
                        children: [
                          const Icon(IconsaxPlusLinear.folder_add),
                          const SizedBox(width: AppSpacing.sm),
                          Text(widget.multipleFiles ? "Déposer des images ici" : "Déposer une image ici",
                              style: AppTypography.meta),
                        ],
                      ),
                    TextButton(
                      onPressed: () => setState(() => inputField = true),
                      child: const Text("Coller une adresse"),
                    ),
                    OutlinedButton(
                      onPressed: dragStart
                          ? null
                          : () async {
                              FilePickerResult? result = await FilePicker.platform.pickFiles(
                                allowMultiple: widget.multipleFiles,
                                allowedExtensions: widget.extensions.toList(),
                                type: FileType.custom,
                                withData: true,
                              );
                              if (result != null && result.count != 0) {
                                List<KinosFile> newFiles = [];
                                await Future.forEach(result.files, (element) async {
                                  newFiles.add(
                                    KinosFile(
                                      name: element.name,
                                      path: element.path,
                                      data: element.bytes,
                                    ),
                                  );
                                });
                                widget.onFilesPicked?.call(newFiles);
                              }
                              FilePicker.platform.clearTemporaryFiles();
                            },
                      child: const Text("Choisir un fichier"),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

bool _parseUrl(String url) {
  if (url.isEmpty) {
    return false;
  }
  if (!Uri.parse(url).isAbsolute) {
    return false;
  }

  if (!hasHttpScheme(url)) {
    return false;
  }
  return true;
}
